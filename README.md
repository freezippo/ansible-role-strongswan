## StrongSwan role

[![CI](https://github.com/freezippo/ansible-role-strongswan/actions/workflows/build.yml/badge.svg?branch=master)](https://github.com/freezippo/ansible-role-strongswan/actions/workflows/build.yml)

Tested on:

- Ubuntu 22.04, and 24.04
- CentOS 9, and 10
- Debian 12 (bookworm), and 13 (trixie)

This role uses a [swanctl.conf-style syntax](https://wiki.strongswan.org/projects/strongswan/wiki/Swanctlconf) (referencing sections, since 5.7.0).

#### Variables

##### General

- `strongswan_swanctl_settings`: [required]: Set all settings for swanctl.conf

##### StrongSwan (server|clients) settings:

- `strongswan_swanctl_config_dir`: [optional, default: `/etc/strongswan/swanctl`]: Directory which contains StrongSwan swanctl.conf
- `strongswan_swanctl_config_file`: [optional, default: `{{ strongswan_swanctl_config_dir }}/swanctl.conf`]: The name of StrongSwan swanctl configuration file
- `strongswan_letsencrypt_enable`: [optional, default: `true`]: Prepare StrongSwan server certificate with Let'sEncrypt
- `strongswan_firewalld_enable`: [optional, default `true`]: Set all needed firewall rules for StrongSwan server
- `strongswan_client`: [optional, default `false`]: Install and configure StrongSwan on clients
- `strongswan_download_cert`: [optional, default `false`]: Download StrongSwan certificate from server host. Should be used with `strongswan_letsencrypt_enable` = `true`
- `strongswan_upload_cert`: [optional, default `false`]: Upload StrongSwan certificate to clients. Should be used with `strongswan_letsencrypt_enable` = `true`

##### Installation Options

- `strongswan_install_from_source`: [optional, default `false`]: Install strongSwan from distribution packages. Set to `true` to build from source.
- `strongswan_from_source_version`: [optional, default `5.9.2`]: Version to install when building from source.
- `skip_apparmor_selinux`: [optional, default `false`]: Skip AppArmor and SELinux configuration tasks.

## Dependencies

### Ansible Collections

This role requires the following Ansible collections:

- `community.general` (>= 3.0.0)
- `ansible.posix` (>= 1.3.0)

Install with:

```bash
ansible-galaxy collection install -r collections/requirements.yml
```

### Ansible Roles

- geerlingguy.certbot

## Variables

### Host vars for StrongSwan Server:

```yaml
# Enable variable below only for first certificate generating
certbot_create_if_missing: yes

certbot_certs:
  - email: email@example.com
    domains:
      - "{{ inventory_hostname }}"

certbot_create_standalone_stop_services: []
```

```yaml
# Set StrongSwan swanctl configuration
# https://wiki.strongswan.org/projects/strongswan/wiki/UsableExamples
strongswan_swanctl_settings:
  connections:
    ikev2-eap:
      version: 2
      rekey_time:  0s
      fragmentation: yes
      proposals: aes192gcm16-aes128gcm16-prfsha256-ecp256-ecp521,aes192-sha256-modp3072,default
      encap: yes
      pools: primary-pool-ipv4
      dpd_delay: 30s
      local-1:
        certs: cert.pem
        id: myid
      remote-1:
        auth: eap-dynamic
        eap_id: "%any"
      children:
        ikev2-eap:
          local_ts: 0.0.0.0/0,::/0
          rekey_time: 0s
          dpd_action: clear
          esp_proposals = aes192gcm16-aes128gcm16-prfsha256-ecp256-modp3072,aes192-sha256-ecp256-modp3072,default
  pools:
    primary-pool-ipv4:
      addrs: 192.168.252.0/24
  secrets:
    eap-user:
      id: user
      secret: Ar3e73tTnp02
```

### Host vars for carol.strongswan.org:

```yaml
strongswan_swanctl_settings:
  connections:
    home:
      encap: yes
      vips: 0.0.0.0
      remote_addrs: moon.strongswan.org
      version: 2
      children:
        home:
          remote_ts: 0.0.0.0/0,::/0
          start_action: none
      local:
        auth: eap-aka
        eap_id: carol
      remote:
        auth: pubkey
        id: moon.strongswan.org
  secrets:
    eap-carol:
      id: carol
      secret: Ar3etTnp
```

## Variables Reference

### Core Settings

| Variable | Required | Default | Description |
|----------|----------|---------|-------------|
| `strongswan_swanctl_settings` | Yes | - | swanctl.conf configuration (dictionary) |
| `strongswan_install_from_source` | No | `false` | Install from source vs distro packages |
| `strongswan_from_source_version` | No | `5.9.2` | Version when building from source |

### Server/Client Configuration

| Variable | Required | Default | Description |
|----------|----------|---------|-------------|
| `strongswan_client` | No | `false` | Install as client vs server |
| `strongswan_letsencrypt_enable` | No | `false` | Use Let's Encrypt certificates |
| `strongswan_firewalld_enable` | No | `false` | Configure firewalld rules |
| `strongswan_download_cert` | No | `false` | Download certs from server |
| `strongswan_upload_cert` | No | `false` | Upload certs to clients |

### Advanced Options

| Variable | Required | Default | Description |
|----------|----------|---------|-------------|
| `strongswan_swanctl_config_dir` | No | `/etc/swanctl/conf.d` | swanctl config directory |
| `strongswan_swanctl_config_file` | No | `{{ strongswan_swanctl_config_dir }}/swanctl.conf` | Config file path |
| `strongswan_dir` | No | `/etc/strongswan.d` | Installation directory |
| `skip_apparmor_selinux` | No | `false` | Skip security policy configuration |

## Playbook Examples

### StrongSwan server with PKI certificates playbook:

```yaml
- hosts: server
  vars:
    strongswan_letsencrypt_enable: false
  roles:
    - freezippo.strongswan
```

### StrongSwan server with Letsencrypt certificates playbook:

```yaml
- hosts: server
  vars:
    strongswan_letsencrypt_enable: true
    certbot_certs:
      - email: janedoe@example.com
        domains:
          - vpn.example.com
  roles:
    - freezippo.strongswan
```

### StrongSwan clients playbook:

```yaml
- hosts:
    - server
  roles:
    - freezippo.strongswan
  vars:
    strongswan_client: true
    strongswan_download_cert: true

- hosts:
    - clients
  roles:
    - freezippo.strongswan
  vars:
    strongswan_upload_cert: true
```

## Testing

### Local Testing with Molecule

Test the role locally using the provided test script:

```bash
# Test default scenario
./test-local.sh

# Test specific scenario
./test-local.sh client
./test-local.sh custom
```

Requirements:
- Docker must be running
- Molecule and molecule-docker installed: `pip install molecule molecule-docker`

The script runs a complete test cycle: syntax check, create instance, converge, idempotence test, verify, and cleanup.

### GitHub Actions

The role is automatically tested using GitHub Actions on every push and pull request against:
- Rocky Linux 9 and 10
- Ubuntu 22.04 (jammy) and 24.04 (noble)
- Debian 12 (bookworm) and 13 (trixie)

#### Todo

1. Remove some dependencies roles to achieve more flexibility.

#### License

BSD 2-clause "Simplified" license

#### Authors Information

Vitaly Yakovenko
Hybridadmin
freezippo