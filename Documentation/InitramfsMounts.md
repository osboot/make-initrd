# Initramfs mounts

Initramfs separates its own virtual filesystem mounts from target root
mounts:

- `/etc/fstab` (generated from user `/etc/fstab`, `/etc/fstab.d/*.conf`, and
  kernel `root=` / `rootflags=` / `rootfstype=` parameters) describes filesystems
  under `$rootmnt` for the booted system.
- `/etc/initrd/fstab` (generated from `/etc/initrd/fstab.d/*.conf`) describes
  initramfs runtime virtual filesystems such as `/dev`, `/run`, `/sys`,
  `/sys/firmware/efi/efivars`, `/dev/pts`, and `/dev/shm`.

This separation keeps `mountfs` configurable without hardcoding mount lists in
init scripts and prevents `all_mounted()` checks from treating initramfs virtual
mounts as target root filesystems.

## Build-time flow

1. Features and user `initrd.mk` files append mount identifiers to
   `INITRD_MOUNTS` and define `RD_MNT_*_<name>` variables.
2. During image generation (`runtime-fstab` target after `create`),
   `features/runtime/bin/create-initrd-fstab` generates
   `/etc/initrd/fstab.d/00-runtime.conf` inside `$ROOTDIR`.
3. At early boot, `init.d/fstab` merges `/etc/initrd/fstab.d/*.conf` (in
   lexicographical order) into `/etc/initrd/fstab`.
4. `init.d/mountfs` sources `mount-sh-functions` to mount declared filesystems
   at startup (`initrd_mount_all`) and move exported filesystems into `$rootmnt`
   before `switch_root` (`initrd_export_mounts`).

## Build-time API (`INITRD_MOUNTS`)

### Declaration variables

- **`INITRD_MOUNTS`** - Space-separated list of mount identifiers. Each name
  must contain only ASCII letters, digits, and underscores (`[A-Za-z0-9_]+`).
  Duplicate names are ignored while preserving the order of first appearance.

For each `<name>` listed in `INITRD_MOUNTS`, the following `RD_MNT_*_<name>`
variables are read:

| Variable | Required | Description |
|----------|----------|-------------|
| `RD_MNT_SOURCE_<name>` | Yes | Device or pseudo-filesystem source (for example `devpts`, `tmpfs`) |
| `RD_MNT_TARGET_<name>` | Yes | Absolute mount point path inside the initramfs (for example `/dev/pts`) |
| `RD_MNT_FSTYPE_<name>` | Yes | Filesystem type passed to `mount -t` |
| `RD_MNT_OPTIONS_<name>` | No | Comma-separated kernel and `x-initrd.*` mount options |
| `RD_MNT_MKDIR_<name>` | No | Directory creation policy (`yes`/`1`/`true`, `no`/`0`/`false`, or octal mode such as `0755` or `1777`) |
| `RD_MNT_EXPORT_<name>` | No | Export policy (`yes`/`1`/`true` appends `x-initrd.export`; otherwise appends `x-initrd.noexport`) |

Notes:

- If `RD_MNT_OPTIONS_<name>` already specifies `x-initrd.mkdir` or
  `x-initrd.mkdir=<mode>`, `RD_MNT_MKDIR_<name>` is not appended again.
- If `RD_MNT_OPTIONS_<name>` already specifies `x-initrd.export` or
  `x-initrd.noexport`, `RD_MNT_EXPORT_<name>` is not appended again.
- Features should set defaults using `?=` (for example
  `RD_MNT_EXPORT_devpts ?= yes`) so `/etc/initrd.mk` can override them.

### Option resolution for `/dev/pts` and `/dev/shm`

When `RD_MNT_OPTIONS_<name>` is empty:

- **`/dev/pts`**: `create-initrd-fstab` inspects host `/etc/fstab` (never
  `/proc/mounts`, which is unsafe in containers and chroots), strips
  initramfs/auto options (`auto`, `noauto`, `nofail`, `x-initrd.*`), resolves
  any symbolic `gid=<group>` to a numeric GID via `getent group`, and falls
  back to `rw,nosuid,noexec,relatime,mode=620,ptmxmode=000[,gid=<tty_gid>]`.
- **`/dev/shm`**: `create-initrd-fstab` inspects host `/etc/fstab` (stripping
  `auto`, `noauto`, `nofail`, and `x-initrd.*`), falling back to
  `rw,nosuid,nodev`.

Whenever `RD_MNT_OPTIONS_<name>` is set explicitly for `RD_MNT_FSTYPE_<name>`
equal to `devpts`, symbolic `gid=<group>` values are also normalized to numeric
GIDs via `getent group`.

### Built-in mounts

`features/runtime/rules.mk` enables the core runtime mounts:

```makefile
INITRD_MOUNTS += dev run sys efivars
```

`features/runtime/config.mk` defines defaults for these mounts as well as
ready-to-use templates (`devpts` and `devshm`) that other features can opt into:

| Name | Source | Target | Type | Mkdir | Export | Enabled by default |
|------|--------|--------|------|-------|--------|--------------------|
| `dev` | `udevfs` | `/dev` | `devtmpfs` | - | `yes` | Yes |
| `run` | `runfs` | `/run` | `tmpfs` | - | `yes` | Yes |
| `sys` | `sysfs` | `/sys` | `sysfs` | - | `no` | Yes |
| `efivars` | `efivarfs` | `/sys/firmware/efi/efivars` | `efivarfs` | - | `no` | Yes |
| `devpts` | `devpts` | `/dev/pts` | `devpts` | `0755` | `no` | Opt-in (`rules.mk`) |
| `devshm` | `shmfs` | `/dev/shm` | `tmpfs` | `1777` | `no` | Opt-in (`rules.mk`) |

### Examples

Opt in to `/dev/pts` only during initramfs execution (for example `dropbear` or
`telnetd`; unmounted before `switch_root` when no other feature exports it):

```makefile
# features/<name>/rules.mk
INITRD_MOUNTS += devpts
```

Opt in to `/dev/pts` and export it across `switch_root` (for example `plymouth`,
whose daemon keeps running after switching to the real root):

```makefile
# features/plymouth/rules.mk
INITRD_MOUNTS += devpts
RD_MNT_EXPORT_devpts ?= yes
```

Declare a custom virtual filesystem mount in a feature:

```makefile
# features/<name>/config.mk
RD_MNT_SOURCE_custom  ?= none
RD_MNT_TARGET_custom  ?= /sys/kernel/debug
RD_MNT_FSTYPE_custom  ?= debugfs
RD_MNT_OPTIONS_custom ?= nodev,noexec,nosuid,nofail
RD_MNT_MKDIR_custom   ?= yes

# features/<name>/rules.mk
INITRD_MOUNTS += custom
```

Override built-in mount options or export policy in `/etc/initrd.mk`:

```makefile
RD_MNT_OPTIONS_devshm = rw,nosuid,nodev,size=128m
RD_MNT_EXPORT_devpts  = no
```

## Runtime fstab and options

`init.d/fstab` builds `/etc/initrd/fstab` from `/etc/initrd/fstab.d/*.conf`.
If multiple entries share the same mount target, later files override earlier
ones. For backward compatibility:

- Entries targeting `/run` or `/sys` in host `/etc/fstab` or `/etc/fstab.d/*.conf`
  are moved into `/etc/initrd/fstab`, with `/run` defaulting to
  `x-initrd.export` if neither `x-initrd.export` nor `x-initrd.noexport` was
  specified.
- If `/dev`, `/run`, or `/sys` is still missing after processing all snippets,
  `init.d/fstab` adds safe built-in fallback entries.

Supported options in `/etc/initrd/fstab`:

| Option | Effect |
|--------|--------|
| `auto` | Mount automatically in `initrd_mount_all` (default behavior) |
| `noauto` | Skip in `initrd_mount_all`; mount only via explicit `initrd_mount` |
| `nofail`, `x-initrd.optional` | Ignore missing kernel filesystem support or missing mount point directory |
| `x-initrd.mkdir`, `x-initrd.mkdir=<mode>` | Create the mount point directory with `mkdir -p` (and `chmod <mode>` if a mode is given) |
| `x-initrd.modprobe=<module>` | Run `modprobe -q <module>` before checking `/proc/filesystems` |
| `x-initrd.fallback=<fstype>` | Fall back to `<fstype>` if the primary filesystem type is unavailable in `/proc/filesystems` |
| `x-initrd.export` | Export the mount to `$newroot` with `mount --move` during `initrd_export_mounts` |
| `x-initrd.noexport` | Do not export the mount; unmount it if nested under an exported parent (default) |

During `stop` in `init.d/mountfs`, `initrd_export_mounts` prevents temporary
initramfs submounts (such as an unexported `/dev/pts`) from leaking into the
real system when `/dev` is moved with `mount --move`:

1. Mounted `x-initrd.noexport` targets nested under an exported parent are
   unmounted deepest-first.
2. Exported mount points (including any legacy `EXPORT_FS` overrides) are moved
   shallowest-first into `$newroot` whenever `$newroot<target>` exists and
   `<target>` is mounted.

## Shell library (`mount-sh-functions`)

Init scripts and runtime handlers can source `mount-sh-functions`:

```bash
. mount-sh-functions
```

Environment variables recognized by the library:

- **`INITRD_FSTAB`** - Path to the initramfs fstab file (default:
  `/etc/initrd/fstab`).
- **`PROC_FILESYSTEMS`** - Path to `/proc/filesystems` (default:
  `/proc/filesystems`).
- **`EXPORT_FS`** - Legacy space-separated list of additional mount targets to
  export during `initrd_export_mounts` (overrides `x-initrd.noexport` for listed
  targets).

Functions:

- **`initrd_mount_defined <target>`** - Returns `0` if `<target>` has an entry
  in `$INITRD_FSTAB`, non-zero otherwise.
- **`initrd_mount <target> [extra_opts]`** - Mounts `<target>` according to its
  entry in `$INITRD_FSTAB`, appending optional `extra_opts` to kernel mount
  options. Succeeds immediately if `<target>` is already a mount point, or if
  `nofail` / `x-initrd.optional` allows skipping a missing filesystem or
  directory.
- **`initrd_umount <target>`** - Unmounts `<target>` if it is currently mounted,
  falling back to `umount -fl` if a normal `umount` fails.
- **`initrd_mount_all [callback]`** - Mounts all `auto` entries in
  `$INITRD_FSTAB` ordered shallowest-first by path depth (skipping already
  mounted targets and unavailable `nofail` / `x-initrd.optional` entries). If
  `callback` is provided, invokes `"$callback" "$target"` instead of calling
  `initrd_mount` directly.
- **`initrd_export_mounts <newroot> [move_cb] [umount_cb]`** - Unmounts mounted
  `x-initrd.noexport` submounts nested under exported parents (deepest-first),
  then moves exported mounts into `<newroot>` (shallowest-first). Optional
  `move_cb` (`"<target>" "<newroot><target>"`) and `umount_cb` (`"<target>"`)
  customize how move and unmount actions are executed and logged.

## See also

- The article about [runtime](BootInitramfs.md).
- About [initramfs services](InitramfsServices.md).
- Configuration overview: [Configuration.md](Configuration.md).
- Feature creation guide: [NewFeature.md](NewFeature.md).
