# Prompt para outra IA compilar o APK do Auristen

Copie o bloco abaixo inteiro e cole na outra IA, **junto com o ZIP do projeto**.
Ele foi escrito para ela saber exatamente o que fazer sem precisar descobrir o
projeto do zero.

---

```text
Preciso que você compile o APK do Auristen, um app Flutter de música local
que está no ZIP anexo. É um projeto pronto (código, testes e documentação);
não quero que você reescreva funcionalidades nem mude o visual.

## O que o app é
Reprodutor de música pessoal e offline, em Flutter/Dart, Android prioritário.
Guarda tudo num SQLite local. Não tem backend, conta, login, sincronização
nem telemetria, e nunca move, copia ou apaga arquivos de áudio do usuário.
A única chamada de rede é opcional: buscar letras no LRCLIB, e só quando o
usuário pede.

## O que eu preciso de você
1. Compilar e me entregar o APK instalável (release, assinado com a chave de
   debug que o projeto já configura).
2. Confirmar as versões usadas na compilação e o tamanho do APK.
3. Se algum ajuste for realmente necessário para compilar, faça o menor
   possível e me diga o que mudou e por quê.

## Ambiente esperado
- Flutter 3.50.3 / Dart 3.14.3. O projeto tem um launcher fixo em
  `tool/flutter`, que baixa exatamente essa versão em
  `~/.cache/flutter-sdk` na primeira execução. Use ele em vez do Flutter do
  sistema, para não mudar a versão.
- JDK 17.
- Android SDK com `platforms;android-36` e `build-tools;36.0.0`
  (ou o que o `flutter doctor` pedir; ajuste apenas o necessário).
- ~8 GB de RAM livres. O Gradle precisa de memória: o
  `android/gradle.properties` já define `-Xmx8G`.

## Como compilar
No diretório raiz do projeto (onde ficam `pubspec.yaml`, `lib/` e `android/`):

    export ANDROID_HOME="$HOME/Android/Sdk"   # ajuste para o seu SDK
    export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
    ./tool/flutter pub get
    ./tool/flutter build apk --release

Ou use o script pronto, que faz isso e copia o resultado para `dist/`:

    ./tool/build-apk.sh

Há também `./tool/build-apk.sh --split` para gerar um APK por arquitetura.

## Detalhes que não podem mudar
- `applicationId`: `app.auristen.auristen`
- `minSdk`/`targetSdk`/`compileSdk`: herdados do Flutter (não fixe valores
  novos sem necessidade).
- Assinatura: `android/app/build.gradle.kts` já usa `signingConfigs.debug`,
  o suficiente para instalar no próprio aparelho. Não crie keystore novo.
- Esquema do SQLite: é cópia fiel de `uploads/auristen_schema.sql`. Não altere
  tabelas nem colunas.
- Abas da biblioteca: Músicas, Artistas, Playlists e Favoritas. Álbuns e
  Gêneros foram removidos de propósito.
- Áudio no Android usa `just_audio` + `audio_service`; no Linux usa
  `just_audio_media_kit`, e o app precisa abrir mesmo sem a libmpv (já tratado
  em `lib/main.dart`; não desfaça isso).

## Verificação antes de me entregar
Rode, na raiz do projeto:

    ./tool/flutter test

Devem passar 45 testes. Se algum falhar, investigue antes de empacotar e me
conte o que encontrou.

Se puder, instale o APK num aparelho ou emulador e confirme:
- o app abre e mostra a barra com Músicas, Artistas, Playlists e Favoritas;
- "Adicionar pasta" abre o seletor de pastas do Android (SAF) e importa
  arquivos sem apagá-los;
- toca uma música, mostra a notificação de reprodução e continua com a tela
  bloqueada;
- a retrospectiva abre e não mostra períodos vazios.

## O que me enviar
- O arquivo `app-release.apk` (ou os APKs por arquitetura).
- Versão do Flutter, do JDK e do Android SDK usadas.
- Resultado do `flutter test` e o que você conseguiu validar no aparelho.
- Lista de qualquer arquivo que você tenha alterado.
```

---

## Se preferir um prompt curto

```text
Compile o APK release do projeto Flutter no ZIP anexo, chamado Auristen.
Use o launcher fixo `./tool/flutter` (Flutter 3.50.3), JDK 17 e Android SDK 36.
Rode `./tool/build-apk.sh` (ou `./tool/flutter build apk --release`), confirme
que os 45 testes passam com `./tool/flutter test`, e me envie o APK com as
versões usadas. Não reescreva o app, não mude o esquema do SQLite nem as abas
(Músicas, Artistas, Playlists, Favoritas) e mantenha a assinatura de debug.
```

## Contexto que já está no projeto

- `README.md` — visão geral e como rodar no Linux.
- `docs/BUILD.md` — dependências de cada sistema e o que já foi verificado.
- `tool/build-apk.sh` — script de compilação do APK, com mensagens de erro
  que explicam o que instalar no Arch.
- `tool/instalar.sh` — instala o app no Linux com atalho no menu.
- `AGENTS.md` — decisões e histórico do projeto.
