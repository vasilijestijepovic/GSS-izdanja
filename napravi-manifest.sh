#!/usr/bin/env bash
# Pravi GSS-update.json od gotovog instalera.
# Upotreba: napravi-manifest.sh <instaler.exe> <vlasnik/repo> <izlazni GSS-update.json>
set -euo pipefail
installer=$1; repo=$2; out=$3

name=$(basename -- "$installer")
if [[ ! $name =~ ^GameSaveSafe-Setup-((0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*))-x64\.exe$ ]]; then
  echo "Neispravno ime instalera: $name" >&2; exit 1
fi
version=${BASH_REMATCH[1]}
bytes=$(stat -c %s -- "$installer")
# GSS odbija prazan instaler i sve preko 512 MB.
if (( bytes == 0 || bytes > 536870912 )); then
  echo "Neispravna veličina instalera: $bytes" >&2; exit 1
fi
if [[ $(head -c 2 -- "$installer") != MZ ]]; then
  echo "Fajl nije Windows program." >&2; exit 1
fi
if [[ -f $out ]]; then
  current=$(jq -r .version "$out")
  newest=$(printf '%s\n' "$current" "$version" | sort -V | tail -1)
  if [[ $newest != "$version" ]]; then
    echo "Verzija $version je starija od objavljene $current." >&2; exit 1
  fi
fi
sha=$(sha256sum < "$installer" | cut -d' ' -f1)
# Kad postoji UpdatePublic.pem, GSS instalira samo ono što je autor potpisao. Potpis (<instaler>.sig) pravi deploy/sign_update.py na njegovom računaru.
signature=""
key=$(dirname -- "$0")/UpdatePublic.pem
if [[ -f $key ]]; then
  [[ -f $installer.sig ]] || { echo "Nedostaje potpis: $name.sig" >&2; exit 1; }
  signature=$(tr -d '\r\n ' < "$installer.sig")
  printf 'GameSaveSafe update\n%s\n%s\n%s\n%s\n' "$version" "$name" "$bytes" "$sha" |
    openssl dgst -sha256 -verify "$key" -signature <(base64 -d <<< "$signature") >&2 ||
    { echo "Potpis ne odgovara instaleru." >&2; exit 1; }
fi
jq -n --arg v "$version" --arg n "$name" --arg s "$sha" --argjson b "$bytes" \
  --arg g "$signature" --arg u "https://github.com/$repo/releases/download/v$version/$name" \
  '{product:"GameSaveSafe",platform:"win-x64",version:$v,installer:$n,sha256:$s,bytes:$b,url:$u} + (if $g=="" then {} else {signature:$g} end)' > "$out.tmp"
mv -- "$out.tmp" "$out"
echo "Spremno: $version, $bytes B, $sha"
