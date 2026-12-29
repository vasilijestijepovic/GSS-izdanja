#!/usr/bin/env bash
# Upisuje brojke u granu "statistika", pa usklađuje GSS-update.json u izdanju "kanal" sa ovim iz glavne grane.
# GitHub broji preuzimanja fajla iz izdanja. Zato se brojke upisuju PRE zamene fajla: nov fajl kreće od nule.
# Čuvaju se samo zbirovi. Nema IP adresa, oznaka računara ni država.
set -euo pipefail
repo=$GITHUB_REPOSITORY; tag=kanal; file=GSS-update.json; csv=brojke.csv
header=vreme_utc,fajl,provere_fajla,nove_provere,preuzimanja_instalera
work=$(mktemp -d); trap 'rm -rf -- "$work"' EXIT

if ! gh release view "$tag" --repo "$repo" >/dev/null 2>&1; then
  gh release create "$tag" --repo "$repo" --prerelease --latest=false \
    --title "Kanal za ažuriranja / Update channel" \
    --notes "Ovaj fajl čita sam GSS. Za instaler otvori najnoviju verziju. / Read by GSS itself. For the installer, open the latest version."
fi

gh api --paginate --slurp "repos/$repo/releases?per_page=100" | jq 'add' > "$work/izdanja.json"
read -r id count digest < <(jq -r --arg t "$tag" --arg f "$file" \
  '[.[]|select(.tag_name==$t)|.assets[]|select(.name==$f)][0] // {} | "\(.id // 0) \(.download_count // 0) \(.digest // "-")"' "$work/izdanja.json")
installers=$(jq '[.[]|select(.draft|not)|.assets[]|select(.name|endswith(".exe"))|.download_count]|add // 0' "$work/izdanja.json")

auth="https://x-access-token:$GH_TOKEN@github.com/$repo.git"
if [[ -n $(git ls-remote "$auth" refs/heads/statistika) ]]; then
  git clone -q --depth 1 --branch statistika "$auth" "$work/s"
else
  git init -q -b statistika "$work/s"
  echo "$header" > "$work/s/$csv"
fi
IFS=, read -r _ last_id last_count _ < <(tail -n 1 "$work/s/$csv")
if [[ $last_id == "$id" ]]; then new=$((count - last_count)); else new=$count; fi
(( new >= 0 )) || new=0
echo "$(date -u +%FT%TZ),$id,$count,$new,$installers" >> "$work/s/$csv"
git -C "$work/s" add "$csv"
git -C "$work/s" -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" commit -qm "Brojke"
git -C "$work/s" push -q "$auth" HEAD:statistika

if [[ $digest != "sha256:$(sha256sum < "$file" | cut -d' ' -f1)" ]]; then
  gh release upload "$tag" "$file" --repo "$repo" --clobber
  echo "Kanal je usklađen: $(jq -r .version "$file")"
fi
