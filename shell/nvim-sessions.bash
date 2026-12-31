# Neovim session commands for Bash (AstroNvim + resession.nvim).
# Source this file from ~/.bashrc or ~/.bash_aliases.
#
#   nvim:session:open [name]  open a named session, or pick one
#   nvim:session:last         open the session autosaved on the last quit
#   nvim:session:here         open the session saved for this folder
#   nvim:session:list         print the named sessions

# Print the names of the saved sessions, one per line.
_nvim_session_names() {
    local file
    for file in "${XDG_DATA_HOME:-$HOME/.local/share}"/nvim/session/*.json; do
        [ -e "$file" ] || continue
        file=${file##*/}
        printf '%s\n' "${file%.json}"
    done
}

# _nvim_session_load <folder> <name>: check that the session exists, then
# load it. The name goes through the environment, so quotes in it are safe.
_nvim_session_load() {
    # resession.nvim stores "/" and ":" as "_" in file names
    local file="${XDG_DATA_HOME:-$HOME/.local/share}/nvim/$1/${2//[\/:]/_}.json"
    if [ ! -f "$file" ]; then
        printf 'No saved session: %s\n' "$2" >&2
        return 1
    fi
    NVIM_SESSION_DIR="$1" NVIM_SESSION_NAME="$2" nvim -c \
        'lua require("resession").load(vim.env.NVIM_SESSION_NAME, { dir = vim.env.NVIM_SESSION_DIR })'
}

nvim:session:open() {
    if [ -n "$1" ]; then
        _nvim_session_load session "$1"
    else
        nvim -c 'lua require("resession").load()'
    fi
}

nvim:session:last() { _nvim_session_load session "Last Session"; }
nvim:session:here() { _nvim_session_load dirsession "$(pwd -P)"; }
nvim:session:list() { _nvim_session_names; }

# Tab-complete session names for nvim:session:open.
_nvim_session_complete() {
    local name
    COMPREPLY=()
    while IFS= read -r name; do
        if [[ $name == "$2"* ]]; then
            COMPREPLY+=("$(printf '%q' "$name")")
        fi
    done < <(_nvim_session_names)
}
complete -F _nvim_session_complete nvim:session:open
