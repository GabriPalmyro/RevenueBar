#!/bin/bash
# Compila e instala o RevenueBar em /Applications.
# Precisa de: Xcode (aberto ao menos uma vez) com um Apple ID logado em Settings > Accounts.
set -euo pipefail
cd "$(dirname "$0")"

command -v xcodebuild >/dev/null || { echo "Instale o Xcode primeiro."; exit 1; }
command -v xcodegen >/dev/null || { command -v brew >/dev/null || { echo "Instale o Homebrew (brew.sh) ou rode: brew install xcodegen"; exit 1; }; brew install xcodegen; }

if [ -z "${TEAM_ID:-}" ]; then
  echo "Times de assinatura encontrados no Xcode:"
  defaults read com.apple.dt.Xcode IDEProvisioningTeamByIdentifier 2>/dev/null \
    | awk -F'"|= |;' '/teamID/{id=$2; gsub(/[ ;]/,"",id)} /teamName/{n=$0; sub(/.*= /,"",n); gsub(/[";]/,"",n); print id"  "n}' | sort -u || true
  read -r -p "Digite o Team ID (10 caracteres) que quer usar: " TEAM_ID
fi

export DEVELOPMENT_TEAM="$TEAM_ID"
xcodegen generate >/dev/null
xcodebuild -project RevenueBar.xcodeproj -scheme RevenueBar -configuration Release \
  -derivedDataPath build -allowProvisioningUpdates build | tail -3

pgrep -x RevenueBar >/dev/null && osascript -e 'quit app "RevenueBar"' || true
rm -rf /Applications/RevenueBar.app
cp -R build/Build/Products/Release/RevenueBar.app /Applications/
open /Applications/RevenueBar.app
echo "Pronto. Clique com o botão direito na área de trabalho > Editar widgets > Receita (gráficos)."
