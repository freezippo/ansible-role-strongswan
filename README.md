## StrongSwan role

[![CI](https://github.com/freezippo/ansible-role-strongswan/actions/workflows/build.yml/badge.svg?branch=master)](https://github.com/freezippo/ansible-role-strongswan/actions/workflows/build.yml)

Installs strongSwan (distribution packages or a source build) and configures it
through `swanctl`. `strongswan.conf` and `swanctl.conf` are rendered from
dictionaries, using the [swanctl.conf syntax](https://docs.strongswan.org/docs/latest/swanctl/swanctlConf.html).

Tested on:

- Debian 12 (bookworm) and 13 (trixie)
- Ubuntu 22.04 (jammy) and 24.04 (noble)
- CentOS Stream 9 and 10

## Requirements

- ansible-core 2.16 or newer.
- Collections `community.general` and `ansible.posix`:

  ```bash
  ansible-galaxy collection install -r collections/requirements.yml
  ```

- Role `geerlingguy.certbot`, only when `strongswan_letsencrypt_enable` is set:

  ```bash
  ansible-galaxy role install -r requirements.yml
  ```

- EL hosts: the `strongswan` package comes from EPEL, and a source build needs
  `mariadb-devel` from CRB. The role enables both by default
  (`strongswan_epel_enable`, `strongswan_crb_enable`). RHEL itself has no
  `epel-release` package in its repositories; point `strongswan_epel_package`
  at the release rpm URL there.

## Variables

Types are validated by `meta/argument_specs.yml`.

### Core settings

| Variable | Default | Description |
|----------|---------|-------------|
| `strongswan_swanctl_settings` | one `ikev2-eap` connection and a pool, no secrets | Content of `swanctl.conf` (connections, pools, secrets). Replaces the default wholesale |
| `strongswan_settings` | see `defaults/main.yml` | Content of the `strongswan.conf` snippet. Replaces the default wholesale |
| `strongswan_client` | `false` | Configure the host as a client; skips the server side NAT rule |
| `strongswan_install_from_source` | `false` | Build from the release archive instead of installing packages |
| `strongswan_from_source_version` | `6.2.0` | Release to build. Bumping it rebuilds and restarts the daemon |
| `strongswan_from_source_checksum` | `""` | `sha256:...` of the release archive. Required for a source build; the download is verified before it is compiled |
| `strongswan_packages` | per OS family | Packages installed when not building from source |
| `strongswan_epel_enable` | `true` | RedHat family: install the EPEL release package first |
| `strongswan_epel_package` | `epel-release` | Name or URL of the EPEL release package |
| `strongswan_crb_enable` | `true` | RedHat family: enable CRB for a source build |
| `strongswan_validate_auth_plugins` | `true` | Fail when a connection uses an EAP method whose plugin charon has not loaded |

The role ships no `secrets` section on purpose. Supply your own credentials,
ideally from an encrypted vault.

The default connection authenticates clients with EAP-MSCHAPv2, which every
supported distribution provides. swanctl accepts a connection whose EAP method
has no plugin behind it and only fails when a peer connects, so the role checks
the loaded plugins at the end of a run and names the missing one. Debian, for
example, does not package `eap-dynamic`.

A change to `swanctl.conf` is loaded into the running daemon with
`swanctl --load-all`; established tunnels stay up. Only a change to
`strongswan.conf`, the certificates or the installed version restarts it.

### Certificates

| Variable | Default | Description |
|----------|---------|-------------|
| `strongswan_letsencrypt_enable` | `false` | Obtain the server certificate with `geerlingguy.certbot` and link it into the swanctl directories |
| `strongswan_letsencrypt_domain` | `""` | Certificate directory under `/etc/letsencrypt/live`; empty picks the first one in sorted order |
| `strongswan_generate_pki` | `false` | Generate a self-signed CA and server certificate with the strongSwan `pki` tool |
| `strongswan_pki_dir` | `~/pki` of the connecting user | Where the CA and server keys are kept. Point it at a root-only path when connecting as a non-root user |
| `strongswan_pki_key_size` | `4096` | RSA key size |
| `strongswan_pki_ca_dn` | `CN=VPN root CA` | Distinguished name of the CA |
| `strongswan_pki_ca_lifetime` | `3650` | CA lifetime in days |
| `strongswan_pki_server_cn` | default IPv4 address | Common name of the server certificate |
| `strongswan_pki_server_sans` | `[strongswan_pki_server_cn]` | Subject alternative names of the server certificate |
| `strongswan_pki_server_lifetime` | `1825` | Server certificate lifetime in days |
| `strongswan_download_cert` | `false` | Fetch the CA and server certificate from this host to the controller |
| `strongswan_upload_cert` | `false` | Copy the certificates staged on the controller to this host |
| `strongswan_local_cert_dir` | `{{ playbook_dir }}/certs` | Controller side staging directory used by the two switches above |

Existing key material is never regenerated. Changing a `strongswan_pki_*` value
only affects hosts where the certificates do not exist yet.

### System integration

| Variable | Default | Description |
|----------|---------|-------------|
| `strongswan_firewalld_enable` | `false` | Open IKE, NAT-T, ESP and AH in firewalld and enable masquerading (RedHat family only) |
| `strongswan_sysctl_tune` | `false` | Write the forwarding sysctl settings |
| `strongswan_sysctl_conf_file` | `/etc/sysctl.d/60-strongswan.conf` | File the sysctl settings are written to |
| `strongswan_sysctl_disable_ipv6` | `false` | Disable IPv6 host-wide as part of the sysctl tuning |
| `strongswan_sysctl_extra` | `{}` | Extra sysctl keys appended to that file; they win over the built-in ones |
| `strongswan_iptables_nat_fix` | `false` | Insert a NAT bypass rule for packets matching an IPsec policy. Not persistent across reboots |
| `strongswan_iptables_bin` | `/usr/sbin/iptables` | iptables binary used by the NAT bypass rule |
| `strongswan_skip_apparmor_selinux` | `true` | Skip the SELinux and AppArmor tasks |
| `strongswan_apparmor_unload_profiles` | `false` | Unload the strongSwan AppArmor profiles. This removes confinement from the VPN daemon; only enable it if the shipped profile blocks swanctl |

### Layout

These follow the distribution packages (or the source build) and rarely need
changing.

| Variable | Debian family | RedHat family | Source build |
|----------|---------------|---------------|--------------|
| `strongswan_dir` | `/etc/strongswan.d` | `/etc/strongswan/strongswan.d` | `/etc/strongswan.d` |
| `strongswan_swanctl_root_dir` | `/etc/swanctl` | `/etc/strongswan/swanctl` | `/etc/swanctl` |
| `strongswan_pki_cmd` | `pki` | `strongswan pki` | `/usr/bin/pki` |

Derived from them: `strongswan_swanctl_config_dir` (`<root>/conf.d`),
`strongswan_swanctl_config_file` (`<config dir>/swanctl.conf`),
`strongswan_conf_file` (`<strongswan_dir>/01-strongswan.conf`).
`strongswan_swanctl_svc` is `strongswan.service`.

### Renamed variables

These used to lack the role prefix. The old names still work as a fallback,
print a deprecation notice, and will be removed in the next major release.

| Old name | New name |
|----------|----------|
| `sysctl_tune` | `strongswan_sysctl_tune` |
| `sysctl_conf_file` | `strongswan_sysctl_conf_file` |
| `sysctl_disable_ipv6` | `strongswan_sysctl_disable_ipv6` |
| `iptables_nat_fix` | `strongswan_iptables_nat_fix` |
| `skip_apparmor_selinux` | `strongswan_skip_apparmor_selinux` |

### Tags

`strongswan-install`, `strongswan-config`, `strongswan-firewall`,
`strongswan-download-cert`, `strongswan-upload-cert`.

## Examples

### AWS Site-to-Site VPN (customer gateway)

AWS gives every VPN connection two tunnels, each with its own outside address
and pre-shared key. The example is route-based: each tunnel is bound to an
XFRM interface through `if_id_in`/`if_id_out`, and routing (static or BGP over
the inside `169.254.x.x/30` addresses) decides what goes into it.

The role configures strongSwan only. Creating the XFRM interfaces, addressing
them, routing and BGP are left to your network configuration, for example:
`ip link add xfrm1 type xfrm dev eth0 if_id 1`.

```yaml
- hosts: vpn_gateway
  roles:
    - role: freezippo.strongswan
      vars:
        # PSK only: none of the EAP plugin packages are needed.
        strongswan_sysctl_tune: true
        strongswan_sysctl_extra:
          # Loose reverse path filtering, traffic may return through either tunnel.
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

The proposals have to match what the tunnel options on the AWS side allow. AWS
also recommends clamping the TCP MSS on the tunnel interfaces (1379 for
IPv4), which is firewall configuration outside this role.

### Server with a self-signed PKI

```yaml
- hosts: server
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
              rekey_time: 0s
              fragmentation: true
              proposals: aes192gcm16-aes128gcm16-prfsha256-ecp256-ecp521,aes192-sha256-modp3072,default
              encap: true
              pools: primary-pool-ipv4
              dpd_delay: 30s
              local-1:
                certs: cert.pem
                id: vpn.example.com
              remote-1:
                auth: eap-mschapv2
                eap_id: "%any"
              children:
                ikev2-eap:
                  local_ts: 0.0.0.0/0,::/0
                  rekey_time: 0s
                  dpd_action: clear
                  esp_proposals: aes192gcm16-aes128gcm16-prfsha256-ecp256-modp3072,aes192-sha256-ecp256-modp3072,default
          pools:
            primary-pool-ipv4:
              addrs: 192.168.252.0/24
          secrets:
            eap-user:
              id: user
              secret: "{{ vault_strongswan_eap_secret }}"
```

### Server with a Let's Encrypt certificate

```yaml
- hosts: server
  roles:
    - role: freezippo.strongswan
      vars:
        strongswan_letsencrypt_enable: true
        strongswan_letsencrypt_domain: vpn.example.com
        # geerlingguy.certbot variables. Enable certbot_create_if_missing for
        # the first run that has to obtain the certificate.
        certbot_create_if_missing: true
        certbot_create_standalone_stop_services: []
        certbot_certs:
          - email: janedoe@example.com
            domains:
              - vpn.example.com
```

### Distributing the server certificates to clients

The server play fetches the certificates to the controller, the client play
pushes them out, so the server has to come first.

```yaml
- hosts: server
  roles:
    - role: freezippo.strongswan
      vars:
        strongswan_generate_pki: true
        strongswan_download_cert: true

- hosts: clients
  roles:
    - role: freezippo.strongswan
      vars:
        strongswan_client: true
        strongswan_upload_cert: true
        strongswan_swanctl_settings:
          connections:
            home:
              encap: true
              vips: 0.0.0.0
              remote_addrs: vpn.example.com
              version: 2
              children:
                home:
                  remote_ts: 0.0.0.0/0,::/0
                  start_action: none
              local:
                auth: eap
                eap_id: carol
              remote:
                auth: pubkey
                id: vpn.example.com
          secrets:
            eap-carol:
              id: carol
              secret: "{{ vault_strongswan_carol_secret }}"
```

## Testing

Scenarios live under `molecule/`:

| Scenario | Covers |
|----------|--------|
| `default` | Package install, server configuration, self-signed PKI |
| `client` | Client configuration |
| `custom` | Custom `strongswan.conf`, PKI parameters, sysctl tuning, renamed variable fallback |
| `pki` | Generated keys and certificates, permissions, chain |
| `letsencrypt` | Linking a (mocked) Let's Encrypt certificate |
| `cert-distribution` | Server and client, certificates moved with download/upload |
| `site-to-site` | Two gateways with a PSK tunnel, traffic sent through it |
| `site-to-site-xfrm` | The same, route-based: tunnel bound to an XFRM interface through `if_id` |
| `firewall` | firewalld rules (RedHat family only) |
| `source-install` | Build from source |

```bash
pip install ansible molecule 'molecule-plugins[docker]' docker

# All scenarios on the default image (debian13, firewall on centos9)
./test-local.sh

# Selected scenarios on another image
MOLECULE_IMAGE=centos9 ./test-local.sh default pki
```

`MOLECULE_IMAGE` is a tag of
[freezippo/ansible-images](https://hub.docker.com/r/freezippo/ansible-images):
`debian12`, `debian13`, `ubuntu-2204`, `ubuntu-2404`, `centos9`, `centos10`.
GitHub Actions runs the same scenarios across all six images on every push and
pull request.

`site-to-site-xfrm` is left out of the default local run. It needs XFRM
interface support in the kernel of the container host (module
`xfrm_interface`), which OrbStack's kernel does not have. A podman machine
works:

```bash
podman machine ssh sudo modprobe xfrm_interface
DOCKER_HOST="unix://$(podman machine inspect --format '{{.ConnectionInfo.PodmanSocket.Path}}')" \
  ./test-local.sh site-to-site-xfrm
```

The machine has to be rootful (`podman machine set --rootful`).

## License

BSD 2-clause "Simplified" license

## Authors

Vitaly Yakovenko, Hybridadmin, freezippo
