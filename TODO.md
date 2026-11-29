# TODO: standalone aur-chroot

## Open issues

- **Mirrorlist bind mount on `--update`.** The host `/etc/pacman.d/mirrorlist`
  is bind-mounted over the container's. If the host file is byte-identical to
  the stock file, pacman replaces it when upgrading `pacman-mirrorlist`, which
  fails on a mount target. Low risk (host mirrorlists are usually edited);
  `arch-nspawn` copies the file instead.
  The same applies to `pacman.conf`, `makepkg.conf` and `makepkg.conf.d` files
  of the same name as a packaged one. Since builds run `pacman -Syuu` in the
  overlay, `--build` is affected as well.
- **Lock conversion is not atomic.** `-U -B` in one call converts the exclusive
  lock on `root.lock` to shared before building; another `--update` can run in
  between. The build then uses the newer container, which is harmless.
- **Stale comment.** The comment above the default config paths in
  `aur-chroot` refers to `$db_name` and `AUR_REPO`. Predates standalone mode.
- **PGP and SSH sources.** `GNUPGHOME` and `SSH_AUTH_SOCK` are not available
  inside the container, so `validpgpkeys` and git+ssh sources fail. Documented
  under BUGS in aur-chroot(1). Sources must not be retrieved on the host.
  Both variables are still passed with `--setenv` on re-exec, without use.
- **`--run` detection is literal.** Option parsing only stops at the command
  if an argument equals `--run`. An abbreviation accepted by getopt (`--ru`)
  is missed, and options of the command are parsed as `aur-chroot` options.
  `--run` as option argument (`-D --run`) is detected falsely.
- **Colons in bind mount paths.** `$PWD`, `PKGDEST`, `LOGDEST`, `SRCDEST`,
  `SRCPKGDEST`, `CacheDir` and `file://` paths, the `-C` and `-M` paths and
  the `makepkg.conf.d` drop-in paths are passed to `--bind` and `--bind-ro`
  unescaped. systemd-nspawn requires `\:` for a colon in a path.
- **Relative bind mount paths.** `-C` and `-M` paths (and `PKGDEST` etc.) are
  not resolved with `realpath`. systemd-nspawn requires an absolute source
  path. `--create` succeeds (pacstrap `-C`), `--update` and `--build` fail.
  Devtools mode accepts relative `-C`/`-M` (arch-nspawn copies the files).
- **makepkg directories override `makepkg.conf`.** `PKGDEST`, `LOGDEST`,
  `SRCDEST` and `SRCPKGDEST` are set to `$PWD` in the container if unset on
  the host, and `BUILDDIR` is set to `$PWD` unconditionally. The environment
  takes precedence, so values in the `makepkg.conf` of the container are
  ignored. Not documented in aur-chroot(1).
- **Build tree is not cleaned.** With `BUILDDIR=$PWD` bind-mounted read-write
  and no `--cleanbuild`, `$PWD/src` and `$PWD/pkg` persist on the host between
  builds; only the root file system is volatile. A `prepare()` with
  `mkdir build` fails on a rebuild, or stale objects are reused. makechrootpkg
  builds in a fresh `/build`. `aur build -C` is not forwarded to `aur-chroot`
  (workaround: `--margs --cleanbuild`). A second `aur chroot -B` in the same
  directory fails with "A package has already been built".
- **Empty `PACKAGER` overrides `makepkg.conf`.** `--setenv=PACKAGER` (also
  `BUILDTOOL`, `BUILDTOOLVER`, `MAKEFLAGS`) is passed unconditionally. If the
  variable is unset on the host, the container gets an empty value, which
  makepkg prefers over `makepkg.conf`: `packager = Unknown Packager`.
- **Shared tree lock.** The comment above the build `systemd-nspawn` call
  assumes that `--volatile` implies `--read-only` and thus a shared lock on
  the directory tree. If systemd-nspawn takes an exclusive, non-blocking lock
  instead, a second concurrent `--build` or `--run` fails with "currently
  busy", and the shared lock on `root.lock` does not help. See below.
- **Checks run before the lock.** Without `--create`, the checks for
  `$directory/root` and `.arch-chroot` run before `lock_root`. A `-U`, `-B`
  or `--run` during a running `--create` exits 20 and advises to remove the
  directory, instead of waiting. `aur-build` always passes `--create`.
- **Host keyring is only copied on `--create`** (pacstrap). Keys added to the
  host keyring afterwards (signed local repository, third-party repository)
  are unknown in the container, and `pacman -Syuu` fails. arch-nspawn imports
  the host keyring on every call.
- **Overlay is a tmpfs.** `--volatile=overlay` keeps all changes to the root
  file system in memory (dependencies, namcap, `HOME=/build` caches), with a
  size limit set by systemd-nspawn. Large `makedepends` may run out of space.
  Workaround: install them in the container (`aur chroot -U pkg...`).
- **All cache directories are writable.** Every `CacheDir` is bind-mounted
  read-write. arch-nspawn only does so for the first.
- **Drop-in stubs.** `--update` runs on the container itself, so bind mounts
  of `makepkg.conf.d` drop-ins leave empty files of the same name in
  `/etc/makepkg.conf.d`. These persist when the host file is removed.
- **`AUR_CHROOT_DEVTOOLS` is only evaluated arithmetically.** A value such as
  `true` or `yes` evaluates to 0 and selects standalone mode.
- **`--setenv` accepts any variable.** The hidden option exports any
  `NAME=VALUE` in the root process, in every mode: `PATH` (contrary to
  aur-chroot(1)), `PS4` with `AUR_DEBUG`. `AUR_CHROOT_DEVTOOLS` is forwarded
  and evaluated arithmetically as root (`x[$(cmd)]`). No escalation, since the
  sudoers rule is already equivalent to root; restrict to the preserved names.
- **`--run` command is not preceded by `--`.** The container runs
  `sudo ... -u builduser "$@"`, so leading words of the command are parsed by
  sudo: `VAR=value`, `-i`, `-s`, `-g`.
- **devtools is still required for the default `makepkg.conf`.** The only
  default outside `/etc/aurutils` is in `/usr/share/devtools`. Without
  devtools and without `-M`, all operations exit 2. aur-chroot(1) states
  that devtools is not required.
- **`--holdver` is not documented** in aur-chroot(1). (`--nocheck` and
  `--ignorearch` are not either, which predates standalone mode.)
- **Other gaps in aur-chroot(1).** Elevation is described for `--create`,
  `--update` and `--build`, not `--run`. The standalone section refers to
  `--status`, which has no entry. SYNOPSIS shows `--run` without a command.
- **zsh completion.** Arguments after `--run` complete as AUR package names.
- **`aur-build` and `--run`.** `aur-build` still runs `makepkg --packagelist`
  (and `makepkg -od` with `--pkgver`) on the host. `aur chroot --run` prints
  host paths, since `PKGDEST` is mounted to the same path in the container.

## To verify on Arch

- End-to-end standalone run (`AUR_CHROOT_DEVTOOLS=0`): `--create`, `-U`,
  `-B`, `-B -N`, `--run makepkg --packagelist`.
- Two concurrent builds plus an `--update`: builds run in parallel, the update
  waits, and `/root` is unchanged after the builds.
- `--register=no --machine=aur-chroot-$$` allows two containers at once.
  Which tree lock does systemd-nspawn take with `--volatile=overlay`: shared
  (as with `--read-only`) or exclusive? Run two `aur chroot -B` on the same
  directory, and `--run` during a build; neither may fail with "Directory
  tree ... is currently busy". `--create` and `--update` take the exclusive
  lock.
- Size limit of the overlay: `df -h /` with `aur chroot --run`. Build a
  package with `makedepends` larger than that limit.
- `aur chroot -U -C ./pacman.conf -M ./makepkg.conf` (relative paths): does
  systemd-nspawn reject the bind mount?
- `PACKAGER` set in the `makepkg.conf` of the container and unset in the
  environment: `packager` in `.PKGINFO` after a build.
- A drop-in in `/etc/aurutils/makepkg-<machine>.conf.d`, then `-U`: is an
  empty file left in `root/etc/makepkg.conf.d`?
- A key added on the host with `pacman-key --lsign-key` after `--create`,
  then `-U` with a repository signed by that key.
- Rebuild in the same directory with a `prepare()` that runs `mkdir build`.
- `aur chroot -B` during a running `aur chroot --create`: exit 20 or wait.
- `aur chroot --run FOO=bar env` and `aur chroot --run -- -i`.
- `--create` without devtools installed and without `-M`.
- `CacheDir` handling of arch-nspawn (first read-write, others read-only) and
  keyring import in `copy_hostconf`, for comparison with devtools mode.
- A failed `--create` (e.g. interrupted pacstrap) leaves a tree without
  `.arch-chroot`, which is rejected with a diagnostic.
- Links in the build directory point to the host `PKGDEST` after a build
  with `PKGDEST` set.
- `--setenv` on re-exec with sudo (without `SETENV` in sudoers), run0 and
  doas; `AUR_DEBUG` traces the root process.
- Elevation through run0 (`AUR_PACMAN_AUTH=run0`), including preserved
  variables and the working directory. The root process uses `$PWD` as
  `BUILDDIR`, for `--chdir` and as bind mount; if run0 does not keep the
  working directory, builds run in the wrong directory. A relative
  `${BASH_SOURCE[0]}` on re-exec fails in the same case.
