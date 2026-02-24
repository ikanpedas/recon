#!/data/data/com.termux/files/usr/bin/bash
set -e

RECON_DIR="$(pwd)"
export GOPATH="$HOME/go"
export PATH="$PATH:$GOPATH/bin"

yes | pkg update
yes | pkg upgrade
yes | pkg install git curl wget unzip tar jq dnsutils golang clang make

mkdir -p "$GOPATH" "$HOME/.gf" "$RECON_DIR/output" "$RECON_DIR/wordlist"

grep -qxF 'export GOPATH=$HOME/go' ~/.bashrc || echo 'export GOPATH=$HOME/go' >> ~/.bashrc
grep -qxF 'export PATH=$PATH:$HOME/go/bin' ~/.bashrc || echo 'export PATH=$PATH:$HOME/go/bin' >> ~/.bashrc

GO_TOOLS=(
github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest
github.com/tomnomnom/assetfinder@latest
github.com/projectdiscovery/httpx/cmd/httpx@latest
github.com/lc/gau/v2/cmd/gau@latest
github.com/tomnomnom/waybackurls@latest
github.com/projectdiscovery/katana/cmd/katana@latest
github.com/projectdiscovery/nuclei/v3/cmd/nuclei@latest
github.com/hahwul/dalfox/v2@latest
github.com/PentestPad/subzy@latest
github.com/ffuf/ffuf/v2@latest
github.com/tomnomnom/gf@latest
github.com/tomnomnom/qsreplace@latest
)

for tool in "${GO_TOOLS[@]}"; do
    go install "$tool"
done

cat > ~/.gau.toml <<EOF
providers = ["wayback","commoncrawl","otx"]
threads = 25
timeout = 15
retries = 2
subs = true
blacklist = ["jpg","jpeg","png","gif","svg","woff","woff2","ttf","css","ico","mp4","mp3","avi","mov","pdf","zip","tar","gz","rar"]
EOF

[ -f ~/.gf/xss.json ] || {
    git clone --depth=1 https://github.com/1ndianl33t/Gf-Patterns.git ~/.gf-patterns
    cp ~/.gf-patterns/*.json ~/.gf/
    rm -rf ~/.gf-patterns
}

[ -d nuclei-templates/.git ] || \
git clone --depth=1 https://github.com/projectdiscovery/nuclei-templates.git nuclei-templates

[ -f wordlist/common.txt ] || \
wget -q https://raw.githubusercontent.com/danielmiessler/SecLists/master/Discovery/Web-Content/common.txt -O wordlist/common.txt

echo "Done. Run: source ~/.bashrc"
