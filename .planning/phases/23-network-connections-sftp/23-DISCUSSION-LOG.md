# Phase 23 discussion log

| Question | Choice | Who |
| --- | --- | --- |
| Engine | System OpenSSH, DMG/Homebrew only | user |
| Passwords | Askpass sheet + "Remember in Keychain" checkbox | user |
| Relaunch | Reconnect remote tabs | user |
| Server file changed while editing | Ask: Overwrite / Keep server copy | user |
| Unknown host key | Show fingerprint, trust on confirm | recommended, accepted |
| ssh config hosts in Connect to Server | Listed | recommended, accepted |
| Sidebar | Servers section, eject when connected | recommended, accepted |
| Quick Look | On-demand under 50 MB; no thumbnails/hover | recommended, accepted |
| Symlinks | Badge, follow on server, copy target | recommended, accepted |
| Folder transfers | Recursive, keep modes and mtimes | recommended, accepted |
| Upload fails | Queue, "Not uploaded", retry, warn on quit | recommended, accepted |
| Open in Terminal | `ssh -t` over the master | recommended, accepted |
| Tests | Throwaway user sshd on a high port | recommended, accepted |
| Timeouts | ConnectTimeout 15s, keepalive 15s×3, ControlPersist 10m | user: "do the best and best known" |
| Concurrency | 2 transfers per server, rest queued | user: "do the best and best known" |
| Remote search | Current-folder filter only | user: "do the best and best known" |
