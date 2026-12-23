#!/bin/bash

have_optdump=('build' 'chroot' 'depends' 'fetch' 'format' 'pkglist'
              'query' 'repo' 'repo-filter' 'repo-parse' 'search'
              'srcver' 'sync' 'vercmp' 'view')
no_optdump=('graph')

default_opts() {
    local cmd corecommands=() dump opts=() script

    for cmd in "${have_optdump[@]}"; do
        script=$(find ../lib -type f -name "aur-$cmd" | head -1)
        [[ -f $script ]] || continue
        # AUR_ASROOT: aur-build, aur-srcver and aur-sync refuse to run as root,
        # also for --dump-options (e.g. with `sudo make install`)
        dump=$(AUR_ASROOT=1 PERL5LIB=../perl "$script" --dump-options) || return
        mapfile -t opts < <(LC_ALL=C sort <<<"$dump")
        corecommands+=("default_cmds[${cmd}]='${opts[*]}'")
    done

    for cmd in "${no_optdump[@]}"; do
        corecommands+=("default_cmds[${cmd}]=''")
    done

    printf '    %s\n' "${corecommands[@]}"
}
