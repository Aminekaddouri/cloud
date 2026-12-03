# Cloud-1

Automated deployment of WordPress on remote Ubuntu servers using Ansible and Docker Compose. This repository implements the mandatory Cloud-1 (version 8) requirements.

## Architecture

Each target server runs an independent stack:

- NGINX: reverse proxy, HTTP-to-HTTPS redirection, TLS termination and phpMyAdmin IP allowlist.
- WordPress: PHP/Apache application.
- MariaDB: SQL database shared by WordPress and phpMyAdmin on that server.
- phpMyAdmin: database administration interface.
- WP-CLI: temporary container used for automatic WordPress installation and verification.

NGINX publishes TCP ports 80 and 443. WordPress and phpMyAdmin join the frontend and backend Docker networks. MariaDB joins only the internal backend network and publishes no host port. Named volumes `wordpress_data` and `mariadb_data` retain application files and database data. Each permanent container uses `restart: unless-stopped`; the Docker systemd service is enabled at boot.

```text
Control node (Ansible) -- SSH/22 --> EC2 instances
Internet -- HTTP/80, HTTPS/443 --> NGINX
                                  |-- / --> WordPress --+
                                  |-- /phpmyadmin/ --> phpMyAdmin --+--> MariaDB
```

Each host has its own database, volumes and TLS certificate. This is parallel deployment, not database replication or load balancing.

## Prerequisites

- Local machine: Ansible, SSH client, Make (optional), and access to the Ansible Galaxy collections.
- Target machines: fresh Ubuntu 22.04 LTS or 24.04 LTS with SSH, Python 3 and sudo privileges. Internet access is required for package and image downloads.
- AWS EC2 instances with public IPv4 addresses. The instances, SSH keys and Security Groups are provisioned separately from this playbook.
- Security Group: allow TCP 22 from the administrator's public IP only; TCP 80 and 443 from intended web clients; no other inbound rules. Restrict web access to the administrator during initial provisioning, then open 80/443 for public access if required.

Check AWS credits and billing before creating resources. Stopped instances can still incur storage charges.

## Configuration

1. Copy `inventory.example.ini` to `inventory.ini` if you do not have a local inventory. Replace the example IP addresses and adjust the SSH username and private key path. Add additional hosts under `[cloud_servers]` as required.
2. Verify each server's SSH host key fingerprint through a trusted channel before accepting it. Host key verification is enabled.
3. Set `wordpress_admin_email` and `phpmyadmin_allowed_ips` in `group_vars/all/vars.yml`. The allowlist must contain trusted public IP addresses or CIDRs. `application_host` defaults to `ansible_host`; the current TLS role expects an IP address, not a DNS name.
4. Configure the encrypted `group_vars/all/vault.yml`. Use `ansible-vault create` if it does not exist, or `ansible-vault edit` if it exists and you know its password. For a new independent deployment, generate fresh random passwords (for example, `openssl rand -hex 24`) for each of the following keys:

   ```yaml
   vault_db_password: "REPLACE_WITH_RANDOM_SECRET"
   vault_db_root_password: "REPLACE_WITH_DIFFERENT_RANDOM_SECRET"
   vault_wordpress_admin_password: "REPLACE_WITH_DIFFERENT_RANDOM_SECRET"
   ```

   Do not replace database passwords on an already initialized deployment without a coordinated password rotation in MariaDB. Never commit a decrypted Vault file or its unlock password. An encrypted Vault supplied with an existing deployment requires its original password; alternatively, create a new Vault for fresh servers.

## Deployment

```bash
make deps
make ping
make check
make deploy
make status
```

Equivalent commands without Make:

```bash
ansible-galaxy collection install -r requirements.yml
ansible all -m ping --ask-vault-pass
ansible-playbook playbook.yml --syntax-check --ask-vault-pass
ansible-playbook playbook.yml --ask-vault-pass
ansible all -b -m command -a 'docker ps' --ask-vault-pass
```

The playbook executes three roles in order: `docker`, `tls`, `application`. It renders `/opt/cloud-1/docker-compose.yml`, `/opt/cloud-1/.env`, `/opt/cloud-1/nginx/default.conf` and TLS files on each server. It initializes WordPress only if it is not already installed and updates its configured home/site URLs when necessary.

The Vault password is entered interactively. No manual Docker installation or WordPress setup is required on a fresh target.

## Access

- WordPress: `https://SERVER_IP/`
- WordPress administration: `https://SERVER_IP/wp-admin/`
- phpMyAdmin: `https://SERVER_IP/phpmyadmin/` (allowed IP addresses only)

The WordPress administrator uses `wordpress_admin_user` and the Vault administrator password. phpMyAdmin uses `wordpress_db_user` and the Vault database user password. Retrieve credentials locally using `ansible-vault view group_vars/all/vault.yml`; never share its plaintext output.

The certificates are self-signed. Retrieve the public certificate over authenticated SSH and verify it before sending credentials:

```bash
IP=SERVER_PUBLIC_IP
ssh -i ~/.ssh/cloud-1-key.pem ubuntu@"$IP" \
  'sudo cat /opt/cloud-1/tls/server.crt' > /tmp/cloud-1-server.crt
curl --cacert /tmp/cloud-1-server.crt -I "https://$IP/"
curl --cacert /tmp/cloud-1-server.crt -I "https://$IP/phpmyadmin/"
curl -I "http://$IP/"
```

The HTTPS endpoints should return 200 from an authorized client; HTTP should redirect to HTTPS. A browser will not automatically trust the self-signed certificate. Do not bypass certificate verification when submitting passwords.

## Validation

The project has been deployed successfully on Ubuntu 24.04.5 LTS and a fresh Ubuntu 22.04.5 LTS EC2 instance using the same playbook. Repeated deployment before the final access-control updates returned `changed=0` and `failed=0` on both hosts. HTTPS certificate verification succeeded on both hosts. A reboot of the first server demonstrated automatic restart of all four containers and HTTPS recovery without rerunning the playbook. TCP port scans found no unexpected open ports; a later targeted scan confirmed ports 22, 80 and 443 open from the administrator's IP and port 3306 filtered on both servers.

Final evaluation checks:

- Rerun `make deploy` and check `changed=0`, `failed=0` and `unreachable=0` for both hosts.
- Check WordPress and log in to phpMyAdmin with the database user to verify the WordPress tables.
- Create an article and upload an image, reboot using `make reboot` (interrupts services), then verify the article, image and account without redeploying.
- Test phpMyAdmin from an unlisted public IP; expect HTTP 403. Verify public WordPress access.
- Verify Security Group inbound rules and optionally scan only your own servers using `nmap -Pn -sT -p 22,80,443,3306 SERVER01_IP SERVER02_IP`.

## Operational limitations

- Certificates are self-signed and currently valid for one year; scheduled certificate renewal is not implemented.
- The existing global Vault configuration shares passwords across hosts. Per-host credentials would improve isolation.
- EC2 public IP addresses can change after stopping and starting instances. Update the inventory and redeploy, then retrieve the new certificate if the IP changes. WordPress home/site URLs are updated by the playbook; embedded media URLs may need migration separately.
- If the administrator's public IP changes, update both the SSH Security Group source and `phpmyadmin_allowed_ips` before redeploying.
- Named volumes survive container recreation and server reboots, but are not backups and do not protect against instance/disk deletion. Do not run `docker compose down -v` unless intentionally deleting application data.
- Image tags and package versions are not immutable; future upstream changes may require compatibility checks.

## AI assistance

ChatGPT was used to assist with architecture, draft Ansible tasks and configuration templates, troubleshooting, and documentation. The deployment was executed and tested by the student, who is responsible for reviewing and explaining the implementation.
