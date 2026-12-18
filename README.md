# strongswan

[![CI](https://github.com/freezippo/ansible-role-strongswan/actions/workflows/build.yml/badge.svg?branch=master)](https://github.com/freezippo/ansible-role-strongswan/actions/workflows/build.yml)

Installs strongSwan, from the distribution packages or from a release archive, and configures it
through `swanctl`: `strongswan.conf` and `swanctl.conf` are rendered from dictionaries in the
[swanctl.conf syntax](https://docs.strongswan.org/docs/latest/swanctl/swanctlConf.html). It can
generate a self-signed PKI or link a Let's Encrypt certificate, and move the certificates from
the server to clients through the controller. Its main use is the customer gateway side of an AWS
Site-to-Site VPN.

The role never reissues an existing CA or key, never ships a credential, and never creates
network interfaces or routes: XFRM interfaces, addressing and BGP belong to the network
configuration of the host.

## Requirements

- Target: Debian 12 or 13, Ubuntu 22.04 or 24.04, CentOS Stream / RHEL / Rocky / Alma 9 or 10,
  with systemd. Root on the target (`become: true` or `ansible_user: root`).
- Controller: ansible-core 2.21 or newer, and the collections `community.general` and
  `ansible.posix`:

  ```sh
  ansible-galaxy collection install -r collections/requirements.yml
  ```

- `geerlingguy.certbot`, only when `strongswan_letsencrypt_enable` is on:

  ```sh
  ansible-galaxy role install -r requirements.yml
  ```

- EL: strongSwan comes from EPEL and a source build needs `mariadb-devel` from CRB. The role
  enables both by default (`strongswan_epel_enable`, `strongswan_crb_enable`). RHEL has no
  `epel-release` package in its own repositories; point `strongswan_epel_package` at the release
  rpm URL there.

## Usage

`requirements.yml` of the playbook repository:

```yaml
roles:
  - name: freezippo.strongswan
    src: https://github.com/freezippo/ansible-role-strongswan.git
    scm: git
    version: master
```

```yaml
- hosts: vpn_gateways
  become: true
  roles:
    - role: freezippo.strongswan
      tags: [strongswan]
```

## What the role does

1. `tasks/main.yml` loads the layout of the distribution packages (`vars/os-<family>.yml`), or of
   a source build (`vars/source.yml`).
2. `tasks/preflight.yml` checks the inputs (below) and reports renamed variables still in use.
3. `tasks/install.yml` creates the `strongswan` system user, enables EPEL on EL, installs the
   packages and creates the swanctl tree (`x509`, `x509ca`, `private` with mode 0700).
4. `tasks/build.yml`, only for a source build: reads the installed version and, when it is not
   the requested one, downloads the archive, verifies its checksum, builds and installs it.
5. `tasks/certificates.yml` links a Let's Encrypt certificate into swanctl, or generates a CA and
   a server certificate with the strongSwan `pki` tool and links those.
6. `tasks/firewall.yml`, EL with `strongswan_firewalld_enable`: opens UDP 500 and 4500, ESP and
   AH in firewalld and masquerades the public zone.
7. `tasks/transfer.yml` fetches the CA and server certificate to the controller
   (`strongswan_download_cert`) and copies them to clients (`strongswan_upload_cert`).
8. `tasks/config.yml` writes `strongswan.conf` and `swanctl.conf`, the sysctl settings, starts
   the daemon, checks the EAP plugins and inserts the NAT bypass rule.

A change to `swanctl.conf` is loaded into the running daemon (`swanctl --load-all`), so
established tunnels stay up. A change to `strongswan.conf`, the certificates or the installed
version restarts the daemon.

### Safety checks

Preflight stops the run, naming the variable and its value, when:

- the OS family is not Debian or RedHat;
- `strongswan_settings`, `strongswan_swanctl_settings` or `strongswan_sysctl_extra` is not a
  dictionary;
- `strongswan_swanctl_settings` still contains the example EAP secret earlier versions shipped;
- a source build has no `X.Y.Z` version or no `sha256:` checksum;
- both `strongswan_letsencrypt_enable` and `strongswan_generate_pki` are on;
- the PKI parameters are out of range (key size, lifetimes, empty names);
- `strongswan_firewalld_enable` is on outside the RedHat family.

At the end of the run, the role fails when a connection authenticates with an EAP method whose
plugin charon has not loaded. swanctl loads such a connection and it fails only when a peer
connects; Debian, for example, does not package `eap-dynamic`.

### What the role never does

- reissue an existing CA, server key or certificate (`creates:` on every `pki` call)
- ship a credential: there is no `secrets` section in the defaults
- unload the AppArmor profiles unless `strongswan_apparmor_unload_profiles` says so
- create XFRM interfaces, addresses, routes or BGP sessions

## Variables

The defaults, each with a comment, are in `defaults/main.yml`.

### Installation

| Variable | Default | Description |
|---|---|---|
| `strongswan_install_from_source` | `false` | Build from the release archive instead of the packages |
| `strongswan_from_source_version` | `6.2.0` | Release to build; bumping it rebuilds and restarts |
| `strongswan_from_source_checksum` | `""` | `sha256:<64 hex>` of the archive, required for a source build |
| `strongswan_packages` | per OS family | Packages installed when not building from source |
| `strongswan_epel_enable` | `true` | EL: install the EPEL release package first |
| `strongswan_epel_package` | `epel-release` | Name or URL of the EPEL release package |
| `strongswan_crb_enable` | `true` | EL: enable CRB for a source build |

### Configuration

| Variable | Default | Description |
|---|---|---|
| `strongswan_swanctl_settings` | one `ikev2-eap` connection and a pool, no secrets | Content of `swanctl.conf`; replaces the default wholesale |
| `strongswan_settings` | see `defaults/main.yml` | Content of the `strongswan.conf` snippet; replaces the default wholesale |
| `strongswan_client` | `false` | Client: skips the NAT bypass rule |
| `strongswan_validate_auth_plugins` | `true` | Fail when an EAP method has no loaded plugin |

### Certificates

| Variable | Default | Description |
|---|---|---|
| `strongswan_letsencrypt_enable` | `false` | Link a certbot certificate into swanctl |
| `strongswan_letsencrypt_domain` | `""` | Directory under `/etc/letsencrypt/live`; empty: the first in sorted order |
| `strongswan_generate_pki` | `false` | Generate a self-signed CA and server certificate |
| `strongswan_pki_dir` | `~/pki` of the connecting user | Where the keys are kept; use a root-only path for a non-root connection |
| `strongswan_pki_key_size` | `4096` | RSA key size: 2048, 3072 or 4096 |
| `strongswan_pki_ca_dn` | `CN=VPN root CA` | Distinguished name of the CA |
| `strongswan_pki_ca_lifetime` | `3650` | CA lifetime, days |
| `strongswan_pki_server_cn` | default IPv4 address | Common name of the server certificate |
| `strongswan_pki_server_sans` | `[strongswan_pki_server_cn]` | Subject alternative names |
| `strongswan_pki_server_lifetime` | `1825` | Server certificate lifetime, days |
| `strongswan_download_cert` | `false` | Fetch the CA and server certificate to the controller |
| `strongswan_upload_cert` | `false` | Copy the staged certificates to this host |
| `strongswan_local_cert_dir` | `{{ playbook_dir }}/certs` | Controller side staging directory |

### System integration

| Variable | Default | Description |
|---|---|---|
| `strongswan_sysctl_tune` | `false` | Write the forwarding sysctl settings |
| `strongswan_sysctl_conf_file` | `/etc/sysctl.d/60-strongswan.conf` | File they are written to |
| `strongswan_sysctl_disable_ipv6` | `false` | Disable IPv6 host-wide |
| `strongswan_sysctl_extra` | `{}` | Extra keys, they win over the built-in ones (`net.ipv4.conf.all.rp_filter: 2` for route-based tunnels) |
| `strongswan_iptables_nat_fix` | `false` | Insert a NAT bypass rule for IPsec traffic, running ruleset only |
| `strongswan_iptables_bin` | `/usr/sbin/iptables` | iptables binary for that rule |
| `strongswan_skip_apparmor_selinux` | `true` | Skip the SELinux and AppArmor tasks |
| `strongswan_apparmor_unload_profiles` | `false` | Unload the strongSwan AppArmor profiles, which removes confinement from charon |
| `strongswan_firewalld_enable` | `false` | EL: open IKE, NAT-T, ESP and AH in firewalld |

### Layout

These follow the packages, or the source build, and rarely need changing.

| Variable | Debian family | RedHat family | Source build |
|---|---|---|---|
| `strongswan_dir` | `/etc/strongswan.d` | `/etc/strongswan/strongswan.d` | `/etc/strongswan.d` |
| `strongswan_swanctl_root_dir` | `/etc/swanctl` | `/etc/strongswan/swanctl` | `/etc/swanctl` |
| `strongswan_pki_cmd` | `pki` | `strongswan pki` | `/usr/bin/pki` |

Derived from them: `strongswan_swanctl_config_dir`, `strongswan_swanctl_config_file`,
`strongswan_conf_file`. The unit is `strongswan_swanctl_svc` (`strongswan.service`).

### Renamed variables

These used to lack the role prefix. The old names still work, print a deprecation notice, and
will be removed in the next major release.

| Old name | New name |
|---|---|
| `sysctl_tune` | `strongswan_sysctl_tune` |
| `sysctl_conf_file` | `strongswan_sysctl_conf_file` |
| `sysctl_disable_ipv6` | `strongswan_sysctl_disable_ipv6` |
| `iptables_nat_fix` | `strongswan_iptables_nat_fix` |
| `skip_apparmor_selinux` | `strongswan_skip_apparmor_selinux` |

### Tags

For the parts that run on their own: `strongswan_install`, `strongswan_config`,
`strongswan_firewall`, `strongswan_download_cert`, `strongswan_upload_cert`. The variables and
preflight run with any of them.

## Examples

### AWS Site-to-Site VPN, customer gateway

AWS gives every VPN connection two tunnels, each with its own outside address and pre-shared key.
This example is route-based: each tunnel is bound to an XFRM interface through
`if_id_in`/`if_id_out`, and routing (static, or BGP over the inside `169.254.x.x/30` addresses)
decides what goes in. The interfaces themselves are part of the host's network configuration,
for example `ip link add xfrm1 type xfrm dev eth0 if_id 1`.

```yaml
- hosts: vpn_gateway
  become: true
  roles:
    - role: freezippo.strongswan
      vars:
        # PSK only: none of the EAP plugin packages are needed.
        strongswan_sysctl_tune: true
        strongswan_sysctl_extra:
          # Traffic may return through either tunnel.
          net.ipv4.conf.all.rp_filter: 2
        strongswan_settings:
          charon:
            # Routes are owned by the routing setup, not by charon.
            install_routes: false
            install_virtual_ip: false
        strongswan_swanctl_settings:
          connections:
            aws-tunnel1:
              version: 2
              local_addrs: 10.0.0.10            # this host
              remote_addrs: 203.0.113.11        # AWS tunnel 1 outside address
              proposals: aes256-sha256-modp2048
              dpd_delay: 10s
              if_id_in: 1
              if_id_out: 1
              local:
                auth: psk
                id: 198.51.100.20               # customer gateway public address
              remote:
                auth: psk
                id: 203.0.113.11
              children:
                aws-tunnel1:
                  local_ts: 0.0.0.0/0
                  remote_ts: 0.0.0.0/0
                  esp_proposals: aes256-sha256-modp2048
                  start_action: start
                  dpd_action: restart
            aws-tunnel2:
              version: 2
              local_addrs: 10.0.0.10
              remote_addrs: 203.0.113.12        # AWS tunnel 2 outside address
              proposals: aes256-sha256-modp2048
              dpd_delay: 10s
              if_id_in: 2
              if_id_out: 2
              local:
                auth: psk
                id: 198.51.100.20
              remote:
                auth: psk
                id: 203.0.113.12
              children:
                aws-tunnel2:
                  local_ts: 0.0.0.0/0
                  remote_ts: 0.0.0.0/0
                  esp_proposals: aes256-sha256-modp2048
                  start_action: start
                  dpd_action: restart
          secrets:
            ike-aws-tunnel1:
              id: 203.0.113.11
              secret: "{{ vault_aws_tunnel1_psk }}"
            ike-aws-tunnel2:
              id: 203.0.113.12
              secret: "{{ vault_aws_tunnel2_psk }}"
```

The proposals have to match the tunnel options on the AWS side. AWS also recommends clamping the
TCP MSS on the tunnel interfaces (1379 for IPv4), which is firewall configuration.

### Remote access server with a self-signed PKI

```yaml
- hosts: vpn_server
  become: true
  roles:
    - role: freezippo.strongswan
      vars:
        strongswan_generate_pki: true
        strongswan_pki_server_cn: vpn.example.com
        strongswan_sysctl_tune: true
        strongswan_swanctl_settings:
          connections:
            ikev2-eap:
              version: 2
              encap: true
              pools: primary-pool-ipv4
              local-1:
                certs: cert.pem
                id: vpn.example.com
              remote-1:
                auth: eap-mschapv2
                eap_id: "%any"
              children:
                ikev2-eap:
                  local_ts: 0.0.0.0/0,::/0
          pools:
            primary-pool-ipv4:
              addrs: 192.168.252.0/24
          secrets:
            eap-user:
              id: user
              secret: "{{ vault_strongswan_eap_secret }}"
```

### Distributing the server certificates to clients

The server play fetches the certificates to the controller, the client play pushes them out, so
the server comes first.

```yaml
- hosts: vpn_server
  become: true
  roles:
    - role: freezippo.strongswan
      vars:
        strongswan_generate_pki: true
        strongswan_download_cert: true

- hosts: vpn_clients
  become: true
  roles:
    - role: freezippo.strongswan
      vars:
        strongswan_client: true
        strongswan_upload_cert: true
```

## Check mode

`--check --diff` works on a configured host and shows the configuration drift. On a host where
strongSwan is not installed yet, it shows the package installation and skips what acts on the
installed software (configuration files, certificates, the unit); those appear on the next check
after a real run. A source build is reported as one "would build" line.

On Debian the `apt` module needs `python3-apt` in check mode. A normal run installs it by itself,
a check-mode run on a host without it fails with a message saying so.

## Tests

Molecule with the Docker driver, on
[freezippo/ansible-images](https://hub.docker.com/r/freezippo/ansible-images)
(`MOLECULE_IMAGE`: `debian12`, `debian13`, `ubuntu-2204`, `ubuntu-2404`, `centos9`, `centos10`).
Every scenario runs converge, idempotence and verify.

| Scenario | Covers |
|---|---|
| `default` | Package install, server configuration, self-signed PKI; EPEL is removed first on EL |
| `client` | Client configuration |
| `custom` | Custom `strongswan.conf`, PKI parameters, sysctl tuning, renamed variable fallback |
| `pki` | Generated keys and certificates, permissions, chain |
| `letsencrypt` | Linking a mocked Let's Encrypt certificate |
| `cert-distribution` | Server and client, certificates moved with download and upload |
| `site-to-site` | Two gateways, PSK tunnel, traffic sent through it |
| `site-to-site-xfrm` | The same, route-based: tunnel bound to an XFRM interface |
| `firewall` | firewalld rules, EL only |
| `source-install` | Build from source |

```sh
pip install 'ansible-core>=2.21' molecule 'molecule-plugins[docker]' docker
./test-local.sh                                   # every scenario on its default image
MOLECULE_IMAGE=centos9 ./test-local.sh default pki
```

`site-to-site-xfrm` needs XFRM interfaces in the kernel of the container host (module
`xfrm_interface`), which OrbStack lacks; a rootful podman machine works:

```sh
podman machine ssh sudo modprobe xfrm_interface
DOCKER_HOST="unix://$(podman machine inspect --format '{{.ConnectionInfo.PodmanSocket.Path}}')" \
  ./test-local.sh site-to-site-xfrm
```

GitHub Actions runs `default` on all six images and every other scenario on one of them for pull
requests and pushes (15 jobs); the weekly schedule and a manual run (`workflow_dispatch`) take the
full matrix of 53.

Check mode was run by hand with `molecule converge -- --check --diff` on a fresh and on a
converged container (Debian 13, CentOS Stream 9, Ubuntu 24.04, Debian 12).

## Not verified

- A tunnel to a real AWS Site-to-Site VPN. The tests run two gateways against each other with
  the same kind of configuration.
- RHEL itself (the tests use CentOS Stream) and the EPEL rpm URL path on it.

## Design notes

- **Why the strongSwan `pki` tool and not `community.crypto`.** It ships with strongSwan, needs
  no collection or Python library on the target, and `creates:` makes reissuing an existing CA
  impossible by accident.
- **Why `swanctl --load-all` instead of a restart.** A restart drops every established tunnel; a
  site-to-site link then waits for DPD or a new trigger to come back.
- **Why the plugin check at the end of the run.** A connection whose EAP method has no plugin is
  accepted by swanctl and only fails when a peer tries to authenticate, typically long after the
  deployment.

## License

BSD 2-clause "Simplified" license. Authors: Vitaly Yakovenko, Hybridadmin, freezippo.
