# StrongSwan Site-to-Site VPN (IKEv2, PSK) on AlmaLinux

Site-to-site IPsec tunnel between two Linux servers using StrongSwan and `swanctl`.
Tested with dummy subnets, since neither host had a private LAN.

## Topology

| | Server A | Server B |
|---|---|---|
| Public IP | `<A_PUBLIC_IP>` | `<B_PUBLIC_IP>` |
| Protected subnet | `10.1.0.0/24` | `10.2.0.0/24` |
| Role | Initiator | Responder |

## 1. Prerequisites (both servers)

```bash
# Test subnet on a dummy interface (skip if a real LAN exists)
nmcli connection add type dummy ifname dummy0 con-name dummy0 ip4 10.X.0.1/24
nmcli connection up dummy0

dnf install -y epel-release
dnf install -y strongswan

echo "net.ipv4.ip_forward=1" > /etc/sysctl.d/99-vpn.conf
sysctl --system
```

## 2. Firewall

Needs UDP 500, UDP 4500 and ESP (protocol 50). Also allow these in any provider-level firewall.

With firewalld, add to the running config, then persist:

```bash
firewall-cmd --add-service=ipsec
firewall-cmd --runtime-to-permanent
```

## 3. Pre-shared key

Generate a key once and use the same value on both servers. Never commit it.

```bash
openssl rand -base64 32
```

## 4. Configuration

`/etc/strongswan/swanctl/swanctl.conf` (Server A shown; on B swap the
local/remote addresses, IDs and traffic selectors).

```
connections {
  s2s {
    version = 2
    local_addrs = <A_PUBLIC_IP>
    remote_addrs = <B_PUBLIC_IP>
    proposals = aes256-sha256-modp2048
    local {
      auth = psk
      id = <A_PUBLIC_IP>
    }
    remote {
      auth = psk
      id = <B_PUBLIC_IP>
    }
    children {
      net {
        local_ts = 10.1.0.0/24
        remote_ts = 10.2.0.0/24
        esp_proposals = aes256-sha256-modp2048
        start_action = start    # Server B: none
        dpd_action = restart
      }
    }
  }
}
secrets {
  ike-s2s {
    id-a = <A_PUBLIC_IP>
    id-b = <B_PUBLIC_IP>
    secret = "<PSK>"
  }
}
```

```bash
chmod 600 /etc/strongswan/swanctl/swanctl.conf
systemctl enable --now strongswan
```

## 5. Verify

```bash
swanctl --list-sas
ping -c3 -I 10.1.0.1 10.2.0.1     # from A
```

Expected: IKE_SA `ESTABLISHED`, child SA `INSTALLED`, 0% packet loss.

## Notes

- Use `start_action = start` on **one side only**. If both sides initiate,
  StrongSwan detects duplicate IKE_SAs and each side deletes the other's,
  leaving no tunnel.
- `swanctl.conf` takes one setting per line. Semicolon-separated
  one-liners fail with `invalid value for: auth`.
- The firewalld `ipsec` service covers UDP 500, UDP 4500 and ESP.
- Both sides must use the same PSK and matching IDs, proposals and mirrored traffic selectors.

## Troubleshooting

```bash
systemctl status strongswan --no-pager -l
journalctl -u strongswan -n 50 --no-pager
swanctl --list-conns
swanctl --list-sas
```

| Symptom | Likely cause |
|---|---|
| No IKE packets arrive | UDP 500/4500 blocked (host or provider firewall) |
| `AUTHENTICATION_FAILED` | PSK or ID mismatch |
| `no proposal chosen` | IKE/ESP proposals differ between peers |
| SA established, ping fails | Routing, `ip_forward`, or mismatched traffic selectors |
| Tunnel keeps dropping and reforming | Both sides initiating (duplicate IKE_SA) |

## Next: Cisco interop

For a real site-to-site with a Cisco peer, replace the test subnets with the real
ones and match the Cisco's phase 1 / phase 2 parameters exactly (IKE version,
encryption, hash, DH group, lifetimes, auth method).
