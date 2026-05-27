#!/bin/bash

set -euo pipefail

EDITOR="${EDITOR:-nano}"

usage() {
    echo "Usage: $0 <command> <path>"
    echo "Commands:"
    echo "  create <path>  Créer un nouveau fichier chiffré"
    echo "  edit   <path>  Editer un fichier chiffré"
    echo "  view   <path>  Afficher le contenu d'un fichier chiffré"
    echo "  rekey  <path>  Changer la passphrase d'un fichier chiffré"
    exit 1
}

check_deps() {
    if ! command -v gpg &>/dev/null; then
        echo "Erreur : gpg n'est pas installé."
        exit 1
    fi
}

ask_passphrase() {
    local prompt="${1:-Passphrase : }"
    read -rsp "$prompt" PASSPHRASE_RESULT
    echo
}

make_tmpfile() {
    # Utilise /dev/shm (RAM) si disponible, sinon /tmp
    if [[ -d /dev/shm ]]; then
        mktemp /dev/shm/.vault_XXXXXX
    else
        mktemp
        echo "Avertissement : /dev/shm indisponible, le fichier temporaire est sur disque." >&2
    fi
}

cmd_create() {
    local path="$1"

    if [[ -f "$path" ]]; then
        echo "Erreur : le fichier '$path' existe déjà. Utilisez 'edit' pour le modifier."
        exit 1
    fi

    # Demande la passphrase avant d'ouvrir l'éditeur
    local passphrase passphrase_confirm
    ask_passphrase "Passphrase : "
    passphrase="$PASSPHRASE_RESULT"
    ask_passphrase "Confirmer la passphrase : "
    passphrase_confirm="$PASSPHRASE_RESULT"

    if [[ "$passphrase" != "$passphrase_confirm" ]]; then
        echo "Erreur : les passphrases ne correspondent pas."
        exit 1
    fi

    local tmpfile
    tmpfile=$(make_tmpfile)
    trap "rm -f $tmpfile" EXIT

    $EDITOR "$tmpfile"

    if [[ ! -s "$tmpfile" ]]; then
        echo "Fichier vide, annulation."
        exit 0
    fi

    printf "%s" "$passphrase" | gpg --batch --passphrase-fd 0 \
        --no-symkey-cache --symmetric --cipher-algo AES256 \
        --output "$path" "$tmpfile"

    echo "Fichier chiffré créé : $path"
}

cmd_edit() {
    local path="$1"

    if [[ ! -f "$path" ]]; then
        echo "Erreur : le fichier '$path' n'existe pas."
        exit 1
    fi

    local tmpfile
    tmpfile=$(make_tmpfile)
    trap "rm -f $tmpfile" EXIT

    local passphrase
    ask_passphrase "Passphrase : "
    passphrase="$PASSPHRASE_RESULT"

    if ! printf "%s" "$passphrase" | gpg --batch --passphrase-fd 0 \
        --no-symkey-cache --decrypt --output - "$path" > "$tmpfile" 2>/dev/null; then
        echo "Erreur : passphrase incorrecte ou fichier corrompu."
        exit 1
    fi

    local checksum_before checksum_after
    checksum_before=$(sha256sum "$tmpfile")

    $EDITOR "$tmpfile"

    checksum_after=$(sha256sum "$tmpfile")

    if [[ "$checksum_before" == "$checksum_after" ]]; then
        echo "Aucune modification, fichier inchangé."
        exit 0
    fi

    printf "%s" "$passphrase" | gpg --batch --passphrase-fd 0 \
        --no-symkey-cache --symmetric --cipher-algo AES256 \
        --output "${path}.tmp" "$tmpfile"
    mv "${path}.tmp" "$path"

    echo "Fichier mis à jour : $path"
}

cmd_view() {
    local path="$1"

    if [[ ! -f "$path" ]]; then
        echo "Erreur : le fichier '$path' n'existe pas."
        exit 1
    fi

    local passphrase
    ask_passphrase "Passphrase : "
    passphrase="$PASSPHRASE_RESULT"

    if ! printf "%s" "$passphrase" | gpg --batch --passphrase-fd 0 \
        --no-symkey-cache --decrypt "$path" 2>/dev/null; then
        echo "Erreur : passphrase incorrecte ou fichier corrompu."
        exit 1
    fi
}

cmd_rekey() {
    local path="$1"

    if [[ ! -f "$path" ]]; then
        echo "Erreur : le fichier '$path' n'existe pas."
        exit 1
    fi

    local tmpfile
    tmpfile=$(make_tmpfile)
    trap "rm -f $tmpfile" EXIT

    # Vérification de l'ancienne passphrase
    local old_passphrase
    ask_passphrase "Ancienne passphrase : "
    old_passphrase="$PASSPHRASE_RESULT"

    if ! printf "%s" "$old_passphrase" | gpg --batch --passphrase-fd 0 \
        --no-symkey-cache --decrypt --output - "$path" > "$tmpfile" 2>/dev/null; then
        echo "Erreur : passphrase incorrecte ou fichier corrompu."
        exit 1
    fi

    # Saisie de la nouvelle passphrase avec confirmation
    local new_passphrase new_passphrase_confirm
    ask_passphrase "Nouvelle passphrase : "
    new_passphrase="$PASSPHRASE_RESULT"
    ask_passphrase "Confirmer la nouvelle passphrase : "
    new_passphrase_confirm="$PASSPHRASE_RESULT"

    if [[ "$new_passphrase" != "$new_passphrase_confirm" ]]; then
        echo "Erreur : les passphrases ne correspondent pas."
        exit 1
    fi

    # Rechiffrement avec la nouvelle passphrase
    printf "%s" "$new_passphrase" | gpg --batch --passphrase-fd 0 \
        --no-symkey-cache --symmetric --cipher-algo AES256 \
        --output "${path}.tmp" "$tmpfile"
    mv "${path}.tmp" "$path"

    echo "Passphrase mise à jour : $path"
}

# --- Main ---

check_deps

if [[ $# -lt 2 ]]; then
    usage
fi

COMMAND="$1"
PATH_ARG="$2"

case "$COMMAND" in
    create) cmd_create "$PATH_ARG" ;;
    edit)   cmd_edit   "$PATH_ARG" ;;
    view)   cmd_view   "$PATH_ARG" ;;
    rekey)  cmd_rekey  "$PATH_ARG" ;;
    *)      usage ;;
esac
