# shellcheck shell=bash
#
# The key writer Android's two key scripts share, run_after_android-001-create-ssh-keys.sh.tmpl and
# run_after_android-013-create-ssh-pems.sh.tmpl, which pull this in through a chezmoi `template`
# directive; lib-key-writer.ps1 is its Windows twin. Files under .chezmoitemplates/ are parsed as
# templates themselves, so this one holds no template action delimiter, not even in a comment.
#
#   start_key_writer <prefix>
#       names the writer in what it prints ([android-ssh-keys], [android-pem-keys]), makes every file
#       created afterwards its owner's alone (umask 077), makes ~/.ssh 700, deletes what a run cut
#       short left there, and has the run delete, when it ends, the temporary file of a key it
#       failed to rename into place
#   save_key <file> <mode>
#       saves the key it reads on stdin as ~/.ssh/<file>, holding the key and one newline, at
#       <mode>: 600 for a private key, 644 for a public one. A file that holds the key already is
#       not written, and only its mode is put right
#
# A key is written to a temporary file in ~/.ssh and then renamed over its file, so an interrupted
# run never leaves half a key, and `mv -T` fails on a folder standing where the key goes rather than
# moving the key into it. No key is ever printed or put on a command line: printf is bash's own.

start_key_writer() {
    _key_writer_prefix="$1"
    _key_writer_folder="$HOME/.ssh"
    _key_writer_pending=""
    umask 077
    mkdir -p "$_key_writer_folder"
    chmod 700 "$_key_writer_folder"
    # A run cut short between writing a key and renaming it into place left the key in a file named
    # as mktemp names them below, which no key's file is: each ends in its type, or in .pub.
    rm -f "$_key_writer_folder"/.key-writer.[[:alnum:]][[:alnum:]][[:alnum:]][[:alnum:]][[:alnum:]][[:alnum:]]
    trap 'if [[ -n "$_key_writer_pending" ]]; then rm -f "$_key_writer_pending"; fi' EXIT
}

save_key() {
    local target="$_key_writer_folder/$1" mode="$2" key
    key="$(cat)"
    if [[ -f "$target" ]] && printf '%s\n' "$key" | cmp -s - "$target"; then
        if [[ "$(stat -L -c %a "$target")" != "$mode" ]]; then
            chmod "$mode" "$target"
            echo "[$_key_writer_prefix] set the mode of \"$target\" to $mode" >&2
        fi
        return 0
    fi
    _key_writer_pending="$(mktemp "$_key_writer_folder/.key-writer.XXXXXX")"
    printf '%s\n' "$key" >"$_key_writer_pending"
    chmod "$mode" "$_key_writer_pending"
    # -T: a folder where the key goes fails the run, rather than receiving the key
    mv -fT "$_key_writer_pending" "$target"
    _key_writer_pending=""
    echo "[$_key_writer_prefix] wrote \"$target\"" >&2
}
