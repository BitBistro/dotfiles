# shellcheck shell=bash
# ~/.bashrc: executed by bash(1) for non-login shells.
# see /usr/share/doc/bash/examples/startup-files (in the package bash-doc)
# for examples

# Make sure .env is loaded for interactive non-login shells (login shells get
# it via .profile; non-interactive bash gets it via $BASH_ENV automatically).
if [ -r "${BASH_ENV:-"$HOME/.env"}" ]; then
    # shellcheck source=/dev/null
    . "${BASH_ENV:-"$HOME/.env"}" || true
fi

# If not running interactively, don't do anything
case $- in
    *i*) ;;
      *) return;;
esac

# If setting term to xterm when it isn't, this will fix line drawing
# commented out for now, because the term should be set properly
if [ -n "$SOMMELIER_VERSION" ]; then
    if echo "$LANG" | command grep -qi utf8; then
        export NCURSES_NO_UTF8_ACS=1
    fi
fi

if [ -e /usr/bin/less ]; then
    PAGER=less
    MANPAGER=less
fi
LESS="FRiX"
EDITOR="vi"
if command -v vim &> /dev/null; then
    EDITOR="vim"
    alias vi='vim'
    alias view='vim -R'
fi
if command -v nvim &> /dev/null; then
    EDITOR="nvim"
    alias vim="nvim"
    alias view="nvim -R"
fi
if ! command -v kubectl &> /dev/null && command -v minikube &> /dev/null; then
    alias kubectl="minikube kubectl --"
fi
if command -v kubectl &>/dev/null; then
    alias k="kubectl"
fi
PS1='$ '

addCDPATH () {
    [ -d "$1" ] || return 0
    if echo "${CDPATH}" | command grep -Evq "(^|:)$1($|:)" ; then
        CDPATH="${CDPATH:-./}:$1"
    fi
}

goto() {
    if [ -n "$1" ]; then
        if _path="$(cd "$1" &>/dev/null && readlink -f .)" && [ -n "$_path" ]; then
            cd "$_path" || return 1
        else
            return 1
        fi
    else
        return 1
    fi
}

resume() {
    local _branch=""
    local _use_branch=""
    local _force=""
    local _file=""
    local _target=""
    local _cmd=""
    local _extra=""

    if [[ "${1:-}" == "-s" || "${1:-}" == "--save" ]]; then
        shift
        if [ $# -eq 0 ] || [ -z "$*" ]; then
            echo "usage: resume -s <command>" >&2
            return 1
        fi
        if [ -n "${_git_branch:-}" ]; then
            _file=".resume-${_git_branch//\//__}"
            rm -f "$_file"
            (umask 077 && printf '%s\n' "$*" > "$_file")
            ln -sf "$_file" .resume
        else
            rm -f .resume
            (umask 077 && printf '%s\n' "$*" > .resume)
        fi
        return 0
    fi

    while [ $# -gt 0 ]; do
        case "$1" in
            -f|--force)
                _force=true
                shift
                ;;
            -b|--branch)
                _use_branch=true
                shift
                if [ $# -gt 0 ] && [[ "$1" != -* ]]; then
                    _branch="$1"
                    shift
                fi
                ;;
            -fb|-bf)
                _force=true
                _use_branch=true
                shift
                if [ $# -gt 0 ] && [[ "$1" != -* ]]; then
                    _branch="$1"
                    shift
                fi
                ;;
            -*)
                echo "usage: resume [-s <command> | [-f] [-b [branch] | <branch>]]" >&2
                return 1
                ;;
            *)
                _use_branch=true
                _branch="$1"
                shift
                ;;
        esac
    done

    if [ -n "$_use_branch" ]; then
        _branch="${_branch:-${_git_branch:-}}"
        if [ -z "$_branch" ]; then
            echo "resume: no branch specified and not on a git branch" >&2
            return 1
        fi
        _file=".resume-${_branch//\//__}"
        if [ -L "$_file" ] || [ ! -f "$_file" ]; then
            echo "resume: $_file not found" >&2
            return 1
        fi
        ln -sf "$_file" .resume
    fi

    if [ -L .resume ]; then
        _target="$(readlink .resume)"
        if [[ "$_target" != .resume-* || "$_target" == */* ]] || [ -L "$_target" ]; then
            echo "resume: unsafe symlink target: $_target" >&2
            return 1
        fi
    fi

    if ! [[ -f .resume && -O .resume && "$(stat -L -c '%a' .resume 2>/dev/null)" = "600" ]]; then
        echo "resume: .resume missing or failed ownership/permission check (expected 0600)" >&2
        return 1
    fi

    if { IFS= read -r _cmd && { IFS= read -r _extra || [ -n "$_extra" ]; }; } < .resume; then
        echo "resume: .resume must contain only a single line" >&2
        return 1
    fi

    if [ -z "$_cmd" ]; then
        echo "resume: .resume is empty" >&2
        return 1
    fi

    if [ -z "$_force" ]; then
        case "${_cmd%% *}" in
            claude|codex|agy|opencode)
                ;;
            *)
                echo "resume: command '${_cmd%% *}' not in allowlist (claude, codex, agy, opencode); pass -f to force" >&2
                return 1
                ;;
        esac
        if [[ "$_cmd" =~ [\;\&\|\<\>\$\`] ]]; then
            echo "resume: command contains shell metacharacters; pass -f to force" >&2
            return 1
        fi
    fi

    printf 'resuming from %s: %s\n' "${_target:-.resume}" "$_cmd"
    eval "$_cmd"
}

# For device specific settings
if [ -r "${HOME}/.env-local" ]; then
    # shellcheck source=/dev/null
    . "${HOME}/.env-local" || true
fi

if [ "$(id -u)" -eq 0 ]; then
    PS1='# '
    mesg n || true
else
    TZ="America/New_York"
    addPATH /usr/local/games
    addPATH /usr/games
    # For Darwin
    addPATH /usr/local/opt/coreutils/libexec/gnubin
    addCDPATH "${HOME}/..."
fi

# and go ...
export GOPATH="$HOME/C/go"
test -d "$GOPATH/bin" || mkdir -p "$GOPATH/bin"
addPATH "$GOPATH/bin"

export PAGER MANPAGER LESS EDITOR
export PS1 PATH

XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-"/run/user/$(id -u)"}"
if [ ! -d "$XDG_RUNTIME_DIR" ]; then
    # systemd-created directory doesn't exist
    XDG_RUNTIME_DIR=$(mktemp -d "/tmp/xdg-runtime-$(id -u)-XXXXXX")
fi

# Check dir has got the correct type, ownership, and permissions
if ! [[ -d "$XDG_RUNTIME_DIR" && -O "$XDG_RUNTIME_DIR" &&
    "$(stat -c '%a' "$XDG_RUNTIME_DIR")" = 700 ]]; then
    chmod 0700 "$XDG_RUNTIME_DIR" &>/dev/null
fi

# append to the history file, don't overwrite it
shopt -s histappend

# for setting history length see HISTSIZE and HISTFILESIZE in bash(1)
export TZ="America/New_York"
export HISTTIMEFORMAT="%F %T "
export HISTSIZE=10000
export HISTFILESIZE=10000
export HISTIGNORE='history'
export HISTCONTROL=ignorespace:erasedups

# check the window size after each command and, if necessary,
# update the values of LINES and COLUMNS.
shopt -s checkwinsize

# set variable identifying the chroot you work in (used in the prompt below)
if [ -z "${debian_chroot:-}" ] && [ -r /etc/debian_chroot ]; then
    prompt_context=$(cat /etc/debian_chroot)
fi

# enable programmable completion features (you don't need to enable
# this, if it's already enabled in /etc/bash.bashrc and /etc/profile
# sources /etc/bash.bashrc).

if ! shopt -oq posix; then
  if [ -f /usr/share/bash-completion/bash_completion ]; then
    # shellcheck source=/dev/null
    . /usr/share/bash-completion/bash_completion || true
  elif [ -f /etc/bash_completion ]; then
    # shellcheck source=/dev/null
    . /etc/bash_completion || true
  fi
  if type brew &>/dev/null; then
    HAS_BREW="true"
    HOMEBREW_PREFIX="$(brew --prefix)"
    if [[ -r "${HOMEBREW_PREFIX}/etc/profile.d/bash_completion.sh" ]]; then
      # shellcheck source=/dev/null
      source "${HOMEBREW_PREFIX}/etc/profile.d/bash_completion.sh" || true
    else
      for COMPLETION in "${HOMEBREW_PREFIX}/etc/bash_completion.d/"*; do
        if [[ -r "$COMPLETION" ]]; then
          # shellcheck source=/dev/null
          source "$COMPLETION" || true
        fi
      done
    fi
  fi
fi

# make less more friendly for non-text input files, see lesspipe(1) and less(1)
[ -x /usr/bin/lesspipe ] && eval "$(SHELL=/bin/sh lesspipe)"

# set a fancy prompt (non-color, unless we know we "want" color)

# uncomment for a colored prompt, if the terminal has the capability; turned
# off by default to not distract the user: the focus in a terminal window
# should be on the output of commands, not on the prompt

color_prompt=
if [ -x /usr/bin/tput ] && tput setaf 1 >&/dev/null; then
    # We have color support; assume it's compliant with Ecma-48
    # (ISO/IEC-6429). (Lack of such support is extremely rare, and such
    # a case would tend to support setf rather than setaf.)
    color_prompt=yes
else
    case "$TERM" in
        xterm-color|*-256color|linux|iTerm*|iterm*) color_prompt=yes;;
    esac
fi

# Do not run command not found and skip the fancy git prompt when running as root

SKIP_GIT_PROMPT=
if [ "$(id -u)" -eq 0 ]; then
    SKIP_GIT_PROMPT=true
    unset command_not_found_handle
fi

# Sets up the fancy or not so fancy prompt

if [ "$color_prompt" = yes ]; then
    # Adds the git branch to your prompt
    if [ -z "$SKIP_GIT_PROMPT" ] && [ -x "/usr/bin/git" ]; then
        _git_branch_color="0m"
        _git_branch=""
        _git_branch_fmt=""
        _git_dirty=""

        # Based on https://github.com/jimeh/git-aware-prompt/blob/master/prompt.sh
        function find_git_branch() {
            _git_branch_color="0m"
            _git_branch=""
            _git_branch_fmt=""
            _git_dirty=""
            if _git_branch=$(/usr/bin/git rev-parse --abbrev-ref HEAD 2> /dev/null); then
                if [[ "$_git_branch" == "master" || "$_git_branch" == "HEAD"  || "$_git_branch" == "main" ]]; then
                    _git_branch_color="33m"
                fi
                local status
                status=$(/usr/bin/git status --porcelain 2> /dev/null)
                if [[ "$status" != "" ]]; then
                    _git_dirty="*"
                fi
                _git_branch_fmt=" ($_git_branch)"
            fi
        }

        if [[ "${PROMPT_COMMAND[*]}" != *find_git_branch* ]]; then
            # On brew, warm git's caches once at shell start so the first prompt isn't slow
            [ -n "$HAS_BREW" ] && /usr/bin/git --version &>/dev/null & disown
            PROMPT_COMMAND=(find_git_branch "${PROMPT_COMMAND[@]}")
        fi
    fi

    # Sets up a super fancy color prompt that includes the git variables. If git prompts are set the prompt will still be fine.
    PS1='${prompt_context:+"(\[\033[0m\]${prompt_context}\[\033[00m\]) "}'
    PS1="${PS1}"'\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w'
    PS1="${PS1}"'\[\033[${_git_branch_color}\]${_git_branch_fmt}'
    PS1="${PS1}"'\[\e[0;31m\]${_git_dirty}\[\033[00m\]${_git_branch_fmt:+" "}\$ '
else
    # set a fancy prompt (non-color, overwrite the one in /etc/profile)
    # but only if not SUDOing and have SUDO_PS1 set; then assume smart user.
    if ! { [ -n "${SUDO_USER}" ] && [ -n "${SUDO_PS1}" ]; }; then
        PS1='${prompt_context:+"$prompt_context "}\u@\h:\w\$ '
    fi
fi

# If this is an xterm set the title to user@host:dir
# shellcheck disable=SC2089
case "$TERM" in
    xterm*|rxvt*)
        PS1='\[\e]0;${prompt_context:+"$prompt_context "}\l@\h: \W\a\]'"$PS1"
        ;;
    *)
        ;;
esac

unset color_prompt SKIP_GIT_PROMPT HAS_BREW
# shellcheck disable=SC2090
export PS1

# flip: toggle between the full prompt and a bare '$ ' (screen shares,
# screenshots, copy-paste demos). PS1 is built once above, so swapping it
# sticks; the git PROMPT_COMMAND hook keeps running either way.
flip() {
    if [[ -n ${_flip_ps1+x} ]]; then
        PS1=$_flip_ps1
        unset _flip_ps1
    else
        _flip_ps1=$PS1
        PS1='\$ '
    fi
}

if [ -z "$SKIP_GPG_AGENT" ] && type gpg-agent &>/dev/null; then
    GPG_TTY=$(tty)
    export GPG_TTY
    export GPG_AGENT_INFO=true
    export GNUPGHOME="${GNUPGHOME:-"$HOME/.gnupg"}"
    export GNUPGCONFIG="${GNUPGHOME}/gpg-agent.conf"
    if test ! -S "$(gpgconf --list-dirs agent-socket)"; then
        if uname -a | grep -q microsoft; then
            gpg-agent --daemon --use-standard-socket &>/dev/null;
        elif command -v systemctl &>/dev/null && systemctl --user -q is-system-running &>/dev/null; then
            systemctl --user enable --now gpg-agent.socket
        fi
    fi
    GPG_SSH_AGENT_SOCKET="$(gpgconf --list-dirs agent-ssh-socket)"
    if [ -z "${SSH_AUTH_SOCK}" ] || [ "${SSH_AUTH_SOCK}" != "${GPG_SSH_AGENT_SOCKET}" ]; then
        export SSH_AUTH_SOCK="${GPG_SSH_AGENT_SOCKET}"
        unset SSH_AGENT_PID
    fi
    if command -v gpg-connect-agent &>/dev/null; then
        gpg-connect-agent UPDATESTARTUPTTY /bye &>/dev/null
    fi
fi

# Aliases

# Fixes terminal when using the alternative character set
# http://www.in-ulm.de/~mascheck/various/alternate_charset/
alias sout='printf "\033[m\033(B\033)0\016\033[?5l\0337\033[r\0338"'
alias sin='printf "\033[m\033(B\033)0\017\033[?5l\0337\033[r\0338"'

# Top 10 memory hogs
alias hogs='ps -eorss,args | sort -nr | pr -TW$COLUMNS | head'

# Random Character Generator
alias rnd='echo $(dd if=/dev/urandom of=>(strings) bs=1024 count=1 2>/dev/null)'

# enable color support of ls and also add handy aliases
if command -v dircolors &>/dev/null; then
    if test -r ~/.dircolors; then eval "$(dircolors -b ~/.dircolors)"; else eval "$(dircolors -b)"; fi
    alias ls='ls --color=auto'
    alias egrep='egrep --color=auto'
    alias fgrep='fgrep --color=auto'
    alias grep='grep --color=auto'
    alias grpe='grep --color=auto'
fi

# Hardened local vault environments
alias frog='~/.config/frogmouth-env/.venv/bin/frogmouth'
alias mcp-proxy='~/.config/mcp-proxy-env/.venv/bin/mcp-proxy'

# Keyring unlock integration
alias git='keys -n && command git'

