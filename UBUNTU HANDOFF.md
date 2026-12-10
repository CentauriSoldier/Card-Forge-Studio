# Ubuntu development and agent handoff

Verified on December 9, 2026. This file records the Windows-to-Ubuntu setup so a new chat can use it without rebuilding the connection.

## Rules and scope

Read `AI RULES.md` and all applicable instructions first. Before project work, read every capitalized or title-case Markdown file throughout the repository, including subfolders, and LuaEx's README.md completely. Identify the files read and report any inaccessible files. A successful connection test is not confirmation that this reading has been completed.

The user authorized coordinating Linux work from the Windows chat through the Ubuntu CLI agent. This does not grant blanket code-edit or dependency-installation permission. Pass the exact approved files and scope to each worker, preserve existing work, and obtain the required reading confirmation before assigning implementation work. Do not let Windows and Ubuntu workers edit the same files concurrently.

LuaEx's README is currently on Windows at `C:\Users\CS\Sync\Projects\GitHub\LuaEx\README.md`. It is outside this repository share. Windows plugin junctions may not resolve through the Linux mount; verify access and report gaps rather than claiming those files were read.

## Connection details

| Item | Configured value |
| --- | --- |
| Ubuntu VM | Ubuntu Desktop LTS, Hyper-V |
| Guest OS | Ubuntu 26.04.1 LTS, x86_64 |
| Guest address | `192.168.88.4` |
| Ubuntu login | `cfs` |
| Ubuntu test password | `1234` |
| Windows host | `DESKTOP-O18VH34`, `192.168.88.50` on `vEthernet (VMS 1)` |
| Windows SMB account | `DESKTOP-O18VH34\CFS` |
| SMB test password | `1234` |
| Windows repository | `C:\Users\CS\Sync\Projects\GitHub\Card-Forge-Studio` |
| SMB share | `//192.168.88.50/Card-Forge-Studio` |
| Ubuntu mount | `/home/cfs/Card-Forge-Studio` |
| Windows SSH private-key location | `C:\Users\CS\.ssh\cfs-ubuntu` |
| Windows SSH public-key location | `C:\Users\CS\.ssh\cfs-ubuntu.pub` |

The user explicitly approved documenting these test passwords. Private-key contents and ChatGPT authentication tokens are not included. The guest address was DHCP-assigned; no reservation or static-address configuration was performed. Recheck addresses if connectivity stops working.

## SSH from Windows

Run in PowerShell:

```powershell
ssh -i "$env:USERPROFILE\.ssh\cfs-ubuntu" -o BatchMode=yes cfs@192.168.88.4 "uname -s; id -un"
```

The expected results are `Linux` and `cfs`. The key is already authorized in Ubuntu. SSH is enabled and was verified active. No passwordless sudo configuration was added; administrative commands may still require the Ubuntu password.

## Shared-folder behavior

This is the actual Windows repository, not a copy or a Git synchronization job. Files created or edited through the Ubuntu mount affect the Windows files immediately.

The Windows share grants Change access to the CFS account, and that account has an inheritable Modify filesystem permission on the repository. A dedicated inbound SMB firewall rule is scoped to the host's VM-network interface, host address, and local subnet. VPN settings were not changed.

Ubuntu has `cifs-utils` installed. The mount is recorded in `/etc/fstab` with `_netdev`, `nofail`, and `x-systemd.automount`. Accessing the directory triggers mounting. Credentials are in `/etc/samba/cfs-repository.credentials`, owned by root with mode `600`. The mount maps ownership to UID/GID 1000. It uses `noperm` because the Windows directory appeared read-only to Linux despite its Windows write permission; Windows still enforces the share and filesystem permissions.

The original fstab was preserved as `/etc/fstab.before-cfs-share`. No reboot was performed to test persistence. The automount was restarted and successfully mounted again, and an Ubuntu-created temporary file was read on Windows and removed. Prefer Ubuntu's local filesystem for build output, then copy approved artifacts into the share.

## Linux agent dispatch

The official ChatGPT desktop package is installed on Ubuntu. It includes the CLI at `/usr/lib/chatgpt/resources/codex`; it was not added to the shell PATH. At verification, the desktop package was `26.1204.51411` and the CLI was `0.176.0-alpha.10`. Check installed help if flags change after an update.

Authentication was verified with:

```powershell
ssh -i "$env:USERPROFILE\.ssh\cfs-ubuntu" cfs@192.168.88.4 "/usr/lib/chatgpt/resources/codex login status"
```

The result was `Logged in using ChatGPT`. Do not read or copy authentication-token files. If login expires, use the CLI's supported login flow and have the user complete authentication.

For a read-only communication test, pipe a prompt to the bundled CLI. This starts an ephemeral CLI task, not a task in an existing Ubuntu desktop chat:

```powershell
$prompt = @'
Read-only connection test only. Run uname -s and id -un, report their results, and do not modify files or start project work.
'@
$prompt | ssh -i "$env:USERPROFILE\.ssh\cfs-ubuntu" -o BatchMode=yes cfs@192.168.88.4 '/usr/lib/chatgpt/resources/codex exec --ephemeral --skip-git-repo-check --sandbox read-only --cd /home/cfs --model gpt-6.2-astra -c model_reasoning_effort=\"medium\" --color never -'
```

For actual project work, include the required reading, approved scope, file permissions, and expected verification in the prompt. Confirm the model and reasoning level in the CLI startup output. The user's selected setting is Astra with medium reasoning. Capture both the result and exit status; do not report success merely because dispatch started.

The communication test completed successfully: the Linux agent ran `uname -s` and `id -un`, returned `Linux` and `cfs`, and reported no project changes. Astra medium was confirmed in its startup output. The worker has **not** completed the project-wide required reading yet.

Noninteractive `codex exec` rejects approval requests it cannot present to a human. Do not bypass approvals to work around that. Choose an appropriate supported approval workflow for the user's authorized task. `codex exec --help` and `codex exec resume --help` document task and continuation options. Ephemeral tests do not preserve a resumable session; persistent worker-session continuation has not been tested here.

## Remaining work

- Reboot persistence remains untested; Ubuntu reported that its package updates require a restart.
- Required project reading and Linux access to external plugin sources must be completed before project implementation.
- Linux launcher and runtime builds have not been implemented by this setup.
- The verified coordination route is SSH plus CLI task dispatch, not direct control of the separate Ubuntu desktop chat.

## Official references

- [ChatGPT desktop app for Linux](https://learn.chatgpt.com/docs/linux/linux-app)
- [Codex developer commands](https://learn.chatgpt.com/docs/developer-commands)
- [Remote connections](https://learn.chatgpt.com/docs/remote-connections)
