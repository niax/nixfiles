#!/usr/bin/env bash
# Offline root CA for host certificates. Run on a machine you trust, keep <ca-dir> offline.
# Usually run as `nix run .#pki -- ...` from the repo root.
#   init <ca-dir>                 create root.key + root.crt (copy root.crt to pki/root.crt)
#   sign <ca-dir> <host> <csr> [days]   sign a host CSR (must be CN=<host>), cert on stdout
#                                       (save as pki/certs/<host>.crt)
set -euo pipefail

cmd=${1:?usage: ca.sh init|sign <ca-dir> ...}
dir=${2:?missing ca-dir}

case "$cmd" in
  init)
    [[ -e "$dir/root.key" ]] && { echo "$dir/root.key already exists" >&2; exit 1; }
    mkdir -p "$dir"
    (umask 077; openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-384 -out "$dir/root.key")
    openssl req -x509 -new -key "$dir/root.key" -sha384 -days 3650 \
      -subj "/CN=Roles Anywhere Root" \
      -addext "basicConstraints=critical,CA:TRUE" \
      -addext "keyUsage=critical,keyCertSign,cRLSign" \
      -out "$dir/root.crt"
    echo "Wrote $dir/root.crt" >&2
    ;;
  sign)
    host=${3:?missing host}
    csr=${4:?missing csr}
    days=${5:-365}
    openssl req -in "$csr" -noout -verify >&2
    subject=$(openssl req -in "$csr" -noout -subject -nameopt RFC2253)
    if [[ "$subject" != "subject=CN=$host" ]]; then
      echo "refusing to sign: CSR has '$subject', expected 'subject=CN=$host'" >&2
      exit 1
    fi
    openssl x509 -req -in "$csr" -CA "$dir/root.crt" -CAkey "$dir/root.key" \
      -sha256 -days "$days" -set_serial "0x$(openssl rand -hex 16)" \
      -extfile <(printf '%s\n' \
        "basicConstraints=critical,CA:FALSE" \
        "keyUsage=critical,digitalSignature" \
        "extendedKeyUsage=clientAuth" \
        "subjectKeyIdentifier=hash" \
        "authorityKeyIdentifier=keyid")
    ;;
  *)
    echo "unknown command: $cmd" >&2; exit 1
    ;;
esac
