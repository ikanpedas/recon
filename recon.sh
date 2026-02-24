#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

TARGET="${1:-}"
[[ -z "$TARGET" ]] && echo "Usage: bash recon.sh target.com" && exit 1

BASE="$(pwd)"
OUT="$BASE/output/$TARGET"
RAW="$OUT/raw"
mkdir -p "$OUT" "$RAW"

RAM_MB=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)

if (( RAM_MB < 1500 )); then
    THREADS=5; DALFOX_WORKER=2; DALFOX_DELAY=50; NUCLEI_RATE=15
elif (( RAM_MB < 3000 )); then
    THREADS=10; DALFOX_WORKER=4; DALFOX_DELAY=30; NUCLEI_RATE=40
else
    THREADS=20; DALFOX_WORKER=6; DALFOX_DELAY=15; NUCLEI_RATE=80
fi

START=$(date +%s)

echo "Domain enumeration"

(
subfinder -d "$TARGET" -silent -all -recursive
assetfinder --subs-only "$TARGET"
) | sort -u > "$OUT/subdomains.txt"

SUB=$(wc -l < "$OUT/subdomains.txt")
echo "+ $SUB subdomains"

httpx -l "$OUT/subdomains.txt" \
      -silent -threads $THREADS -mc 200 \
      > "$OUT/live.txt" || true

LIVE=$(wc -l < "$OUT/live.txt")
echo "+ $LIVE live domains"

[[ ! -s "$OUT/live.txt" ]] && echo "Done." && exit 0

echo "Collecting URLs"

cat "$OUT/live.txt" | gau --threads $THREADS > "$RAW/gau.txt"
cat "$OUT/live.txt" | waybackurls > "$RAW/wayback.txt"
katana -list "$OUT/live.txt" -silent -depth 2 > "$RAW/katana.txt"

cat "$RAW/gau.txt" "$RAW/wayback.txt" "$RAW/katana.txt" \
| sed 's/#.*//' \
| grep -Ff "$OUT/live.txt" \
| grep -Ev "\.(jpg|jpeg|png|gif|svg|css|woff2?|ttf|eot|pdf|mp4|zip|rar|7z|exe|ico)$" \
| grep -Ev "utm_|fbclid|sessionid" \
| sort -u > "$RAW/all_urls.txt"

httpx -l "$RAW/all_urls.txt" \
      -silent -threads $THREADS -mc 200 -timeout 5 \
      > "$OUT/urls.txt" || true

URLS=$(wc -l < "$OUT/urls.txt")
echo "+ $URLS live URLs"

echo "Extracting params"

grep "=" "$OUT/urls.txt" \
| sed 's/=[^&]*/=FUZZ/g' \
| sort -u > "$RAW/all_params.txt"

httpx -l "$RAW/all_params.txt" \
      -silent -threads $THREADS -mc 200 -timeout 5 \
      > "$OUT/params.txt" || true

PARAM=$(wc -l < "$OUT/params.txt")
echo "+ $PARAM live params"

echo "Running Dalfox"

if [[ -s "$OUT/params.txt" ]]; then
    dalfox file "$OUT/params.txt" \
        --mass-worker $DALFOX_WORKER \
        --timeout 4 \
        --delay $DALFOX_DELAY \
        --only-poc r \
        --skip-bav \
        --silence \
        --no-color \
        > "$OUT/dalfox.txt" 2>/dev/null || true
else
    touch "$OUT/dalfox.txt"
fi

echo "+ Dalfox done"

echo "Running Nuclei"

nuclei -l "$OUT/live.txt" \
       -severity medium,high,critical \
       -rate-limit $NUCLEI_RATE \
       -silent > "$OUT/nuclei.txt" || true

END=$(date +%s)
TIME=$((END-START))

CRIT=$(grep -c "\[critical\]" "$OUT/nuclei.txt" 2>/dev/null || echo 0)
HIGH=$(grep -c "\[high\]" "$OUT/nuclei.txt" 2>/dev/null || echo 0)

echo

if [[ $CRIT -gt 0 ]]; then
    echo "CRITICAL findings: $CRIT"
elif [[ $HIGH -gt 0 ]]; then
    echo "HIGH findings: $HIGH"
elif [[ -s "$OUT/dalfox.txt" ]]; then
    echo "XSS found"
else
    echo "No major findings"
fi

echo "Threads: $THREADS | Dalfox workers: $DALFOX_WORKER | RAM: ${RAM_MB}MB"
echo "Done."
echo
