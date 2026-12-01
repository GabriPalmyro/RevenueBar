# RevenueBar

Widget de macOS com os números do RevenueCat dos seus apps: MRR, assinaturas ativas, receita dos últimos 28 dias, trials, novos clientes e clientes ativos, cada um com gráfico. Mostra um app ou soma vários.

Feito em SwiftUI + WidgetKit. Sem servidor: o widget fala direto com a API v2 do RevenueCat.

## Instalar

Precisa de macOS 14+, Xcode e um Apple ID logado no Xcode (Settings > Accounts). A conta gratuita serve.

```bash
git clone https://github.com/GabriPalmyro/RevenueBar.git
cd RevenueBar
./install.sh
```

O script pede o Team ID (aparece na lista) e instala em `/Applications`.
Não há binário pronto: o app é assinado com o seu Apple ID, e é isso que deixa o macOS aceitar o widget.
Com conta gratuita a assinatura expira em cerca de 7 dias; rode `./install.sh` de novo para renovar.

## Usar

1. Abra o RevenueBar e clique em **Adicionar projeto**.
2. Preencha nome, `project_id` (`proj...`, na URL do dashboard) e uma chave **secreta v2** do RevenueCat
   (Project settings > API keys, permissão de leitura de charts e métricas).
   Um projeto por app; o app seguinte é só mais uma linha.
3. **Salvar e atualizar**.
4. Na área de trabalho: botão direito > **Editar widgets** > **Receita (gráficos)**.
   No widget, escolha o app, ou deixe vazio para somar todos.

## Onde ficam as chaves

Em `~/Library/Application Support/RevenueBar/projects.json`, só na sua máquina, com permissão 600 e em texto puro.
Nada é enviado a lugar nenhum além da API do RevenueCat. Use chaves só de leitura.

## Limites

- Não mostra a lista de compras recentes: a API v2 não tem esse feed (só via webhook, que exige servidor).
- O widget atualiza a cada ~30 minutos. A API tem limite de 25 requisições por minuto por projeto.
