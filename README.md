# ValidaStock — primeira versão (MVP)

Aplicativo Android em Flutter para controle local de estoque e validade.

## O que já está incluído
- Cadastro de produtos com nome, quantidade, caixa/unidade, validade e lote opcional.
- Produtos começam no Estoque.
- Transferência de quantidade parcial ou total para Prateleira.
- A transferência desconta a quantidade do Estoque e cria o registro na Prateleira.
- Histórico com produto, quantidade, tipo, origem/destino, data/hora, validade e lote.
- Indicadores de produtos próximos (60 dias) e vencidos.
- Notificações locais programadas para 60, 30, 15, 7 e 0 dias antes da validade.
- Dados guardados localmente no aparelho.

## Como executar
1. Instale Flutter SDK e Android Studio.
2. Crie um projeto Flutter vazio chamado `validastock` (ou use esta pasta como projeto).
3. Substitua `pubspec.yaml`, `lib/main.dart` e `android/app/src/main/AndroidManifest.xml` pelos arquivos deste pacote.
4. No terminal, dentro da pasta do projeto:
   ```bash
   flutter pub get
   flutter run
   ```
5. Para gerar APK:
   ```bash
   flutter build apk --release
   ```
   O APK será criado em `build/app/outputs/flutter-apk/app-release.apk`.

## Observações importantes
- Esta é a primeira versão funcional de código-fonte, ainda não é um APK instalado.
- As notificações dependem da permissão de notificações do Android. O Android pode limitar a entrega em segundo plano conforme fabricante e economia de bateria.
- Os dados ficam apenas no aparelho nesta versão. Sincronização entre amigos, login, backup em nuvem, leitura de código de barras e edição/exclusão avançada ainda não estão incluídos.
- A transferência cria um item separado na Prateleira para manter a quantidade e a validade do lote rastreáveis.
