#!/bin/bash
# Gera o zip assinado (Developer ID) e notarizado, e publica no GitHub Releases.
# Uso: ./release/release.sh 1.2.0
# Pré-requisito (uma vez): xcrun notarytool store-credentials revenuebar-notary --apple-id <email> --team-id 3DQJ3948BA
set -euo pipefail
cd "$(dirname "$0")/.."
V="${1:?versão, ex: 1.2.0}"
PROFILE="${NOTARY_PROFILE:-revenuebar-notary}"
export DEVELOPMENT_TEAM=3DQJ3948BA
W=$(mktemp -d)

sed -i '' "s/MARKETING_VERSION: \".*\"/MARKETING_VERSION: \"$V\"/" project.yml
xcodegen generate >/dev/null
xcodebuild -project RevenueBar.xcodeproj -scheme RevenueBar -configuration Release \
  -archivePath "$W/rb.xcarchive" -allowProvisioningUpdates archive | tail -1
xcodebuild -exportArchive -archivePath "$W/rb.xcarchive" -exportPath "$W/out" \
  -exportOptionsPlist release/ExportOptions.plist -allowProvisioningUpdates | tail -1

ditto -c -k --keepParent "$W/out/RevenueBar.app" "$W/submit.zip"
xcrun notarytool submit "$W/submit.zip" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$W/out/RevenueBar.app"
spctl -a -vv "$W/out/RevenueBar.app"

ZIP="RevenueBar-$V.zip"
ditto -c -k --keepParent "$W/out/RevenueBar.app" "$ZIP"
git add -A && git commit -qm "RevenueBar $V" || true
git push -q origin main
gh release create "v$V" "$ZIP" --repo GabriPalmyro/RevenueBar --title "RevenueBar $V" \
  --notes "Baixe o RevenueBar-$V.zip, descompacte e arraste o app para Aplicativos. Depois: botão direito na área de trabalho > Editar widgets > Receita (gráficos)."
rm -f "$ZIP"
echo "Publicado: https://github.com/GabriPalmyro/RevenueBar/releases/tag/v$V"
