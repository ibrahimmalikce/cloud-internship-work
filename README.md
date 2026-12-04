# DevOps Troubleshooting Runbooks

Real-world issues encountered and resolved during hands-on sysadmin/DevOps work.

## Runbooks

| File | Description |
|---|---|
| tomcat-almalinux-fix.md | Apache Tomcat systemd startup failure on AlmaLinux |
| github-actions-runner-setup.md | GitHub Actions self-hosted runner setup on AlmaLinux 9 |
| adminapiREADME.md | CI/CD for an admin API |
| multi-server-cicd-deploy.md | Extending GitHub Actions CI/CD to deploy the same build across multiple Tomcat servers |
| bare-metal-provisioning.md| Bare-metal server provisioning: Physical assembly, BIOS flash, RAID 1 setup, and AlmaLinux 9 OS deployment |
| Site-to-Site VPN: AWS VPC ↔ Simulated On-Prem (strongSwan).md| A hands-on lab where I connect an AWS VPC to a simulated "on-prem" network over an IPsec Site-to-Site VPN, using Terraform for the AWS side and strongSwan on an Ubuntu EC2 instance as the customer gateway.  |
| Artemis consumer stop | Investigated the issue of consumers stopping in the Artemis system. |
| strongswan-site-to-site.md | StrongSwan IKEv2 site-to-site VPN between two AlmaLinux servers using PSK auth, tested with dummy subnets |
| Automated Tomcat 11 Server Provisioning | A Bash script that provisions a fresh Linux server with Java 21 and Apache Tomcat 11, then hardens SSH. |
## Environment

Beyond Systems IT Internship — Lagos, Nigeria
Servers: Dell PowerEdge R420, Dell PowerEdge (R820), AlmaLinux
