#!/usr/bin/env bash
# Run as root on each server:
#   BEYOND_PASS='xxx' TOMCAT_PASS='yyy' bash setup-tomcat-server.sh
# Works on Debian/Ubuntu and RHEL/Rocky/Alma/Amazon Linux.
set -euo pipefail

: "${BEYOND_PASS:?set BEYOND_PASS}"
: "${TOMCAT_PASS:?set TOMCAT_PASS}"
TOMCAT_USER_NAME="${TOMCAT_USER_NAME:-tcadmin}"
TC_PORT=8585
SSH_PORT=4305
TC_HOME=/opt/tomcat

if command -v apt-get >/dev/null; then PM=apt; SUDO_GRP=sudo; else PM=dnf; SUDO_GRP=wheel; fi

echo "== 1. Java 21"
if [ "$PM" = apt ]; then
  apt-get update -y
  apt-get install -y openjdk-21-jdk curl tar
else
  dnf install -y java-21-openjdk-devel curl tar
fi
JAVA_HOME_DIR="$(dirname "$(dirname "$(readlink -f "$(command -v javac)")")")"
java -version

echo "== 2. Tomcat 11 as a service"
id tomcat &>/dev/null || useradd -r -m -U -d "$TC_HOME" -s /usr/sbin/nologin tomcat
VER="$(curl -fsSL https://downloads.apache.org/tomcat/tomcat-11/ | grep -oP 'v11\.0\.\d+' | sort -uV | tail -1)"
echo "Installing Tomcat ${VER#v}"
if [ ! -x "$TC_HOME/bin/catalina.sh" ]; then
  curl -fsSL "https://downloads.apache.org/tomcat/tomcat-11/${VER}/bin/apache-tomcat-${VER#v}.tar.gz" -o /tmp/tomcat.tgz
  tar -xzf /tmp/tomcat.tgz -C "$TC_HOME" --strip-components=1
  chmod +x "$TC_HOME"/bin/*.sh
fi
chown -R tomcat:tomcat "$TC_HOME"

echo "== 3. Port 8080 -> $TC_PORT"
sed -i "s/port=\"8080\"/port=\"${TC_PORT}\"/" "$TC_HOME/conf/server.xml"

echo "== 4. Tomcat gets 50% of total memory"
cat > /etc/systemd/system/tomcat.service <<EOF
[Unit]
Description=Apache Tomcat 11
After=network.target

[Service]
Type=forking
User=tomcat
Group=tomcat
Environment=JAVA_HOME=${JAVA_HOME_DIR}
Environment=CATALINA_HOME=${TC_HOME}
Environment=CATALINA_BASE=${TC_HOME}
Environment=CATALINA_PID=${TC_HOME}/temp/tomcat.pid
Environment="CATALINA_OPTS=-XX:InitialRAMPercentage=50.0 -XX:MaxRAMPercentage=50.0"
ExecStart=${TC_HOME}/bin/startup.sh
ExecStop=${TC_HOME}/bin/shutdown.sh
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF

echo "== 5. Tomcat user with manager-gui"
python3 - "$TC_HOME/conf/tomcat-users.xml" "$TOMCAT_USER_NAME" "$TOMCAT_PASS" <<'PY'
import sys, re
path, user, pw = sys.argv[1:4]
s = open(path).read()
s = re.sub(r'\s*<role rolename="manager-gui"\s*/>', '', s)
s = re.sub(r'\s*<user username="%s"[^>]*/>' % re.escape(user), '', s)
add = '  <role rolename="manager-gui"/>\n  <user username="%s" password="%s" roles="manager-gui"/>\n' % (user, pw)
s = s.replace('</tomcat-users>', add + '</tomcat-users>')
open(path, 'w').write(s)
PY
chmod 640 "$TC_HOME/conf/tomcat-users.xml"; chown tomcat:tomcat "$TC_HOME/conf/tomcat-users.xml"

echo "== 6. Manager reachable from the Internet"
for f in "$TC_HOME/webapps/manager/META-INF/context.xml"; do
  if grep -q RemoteCIDRValve "$f"; then
    sed -i -E 's/allow="[^"]*"/allow="0.0.0.0\/0,::\/0"/' "$f"   # Tomcat 11 uses CIDR notation
  else
    sed -i -E 's/allow="[^"]*"/allow=".*"/' "$f"                  # RemoteAddrValve uses regex
  fi
done

systemctl daemon-reload
systemctl enable --now tomcat

echo "== 8/9. User 'beyond' + sudo"
id beyond &>/dev/null || useradd -m -s /bin/bash beyond
echo "beyond:${BEYOND_PASS}" | chpasswd
usermod -aG "$SUDO_GRP" beyond

echo "== Firewall"
if command -v ufw >/dev/null && ufw status | grep -q active; then
  ufw allow ${SSH_PORT}/tcp; ufw allow ${TC_PORT}/tcp
elif command -v firewall-cmd >/dev/null && systemctl is-active --quiet firewalld; then
  firewall-cmd --permanent --add-port=${SSH_PORT}/tcp --add-port=${TC_PORT}/tcp
  firewall-cmd --reload
fi
if command -v getenforce >/dev/null && [ "$(getenforce)" = Enforcing ]; then
  command -v semanage >/dev/null || dnf install -y policycoreutils-python-utils
  semanage port -a -t ssh_port_t -p tcp ${SSH_PORT} 2>/dev/null || true
fi

echo "== 7/10. SSH port ${SSH_PORT} + disable root login"
CFG=/etc/ssh/sshd_config
sed -i -E '/^\s*#?\s*Port\s+/d; /^\s*#?\s*PermitRootLogin\s+/d' "$CFG"
{ echo "Port ${SSH_PORT}"; echo "PermitRootLogin no"; } >> "$CFG"
# drop-in files can override the main config
[ -d /etc/ssh/sshd_config.d ] && sed -i -E '/^\s*(Port|PermitRootLogin)\s+/d' /etc/ssh/sshd_config.d/*.conf 2>/dev/null || true
sshd -t
if systemctl cat ssh.socket &>/dev/null; then
  systemctl disable --now ssh.socket 2>/dev/null || true
  systemctl daemon-reload
  systemctl enable ssh
  systemctl restart ssh
else
  systemctl restart sshd 2>/dev/null || systemctl restart ssh
fi
ss -tlnp | grep sshd || true

echo
echo "DONE. Test from a NEW terminal before closing this one:"
echo "  ssh -p ${SSH_PORT} beyond@<server-ip>"
echo "  http://<server-ip>:${TC_PORT}/manager/html  (user: ${TOMCAT_USER_NAME})"
