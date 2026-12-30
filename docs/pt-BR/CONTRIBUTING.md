# Como contribuir com o Graved

[English](../../CONTRIBUTING.md) · **Português (Brasil)**

Obrigado por querer ajudar. Escreva em português ou inglês, como preferir.

## Sem escrever código

- **Teste em outro Mac.** O Graved só foi testado em um MacBook com chip Apple e macOS 26. Conte como foi em um Mac com Intel ou no macOS 15.
- **Teste com os apps que você usa.** Se faltou uma gravação, se ela começou tarde ou terminou cedo, abra uma issue com o nome do app.
- **Corrija os textos.** Aponte o que estiver confuso ou mal escrito, em qualquer um dos idiomas.

**Nunca anexe uma gravação**, sua ou de outra pessoa: as issues são públicas.

## O que não entra

As pessoas deixam um microfone nas mãos do Graved. Isto quebraria essa confiança, então não é aceito:

- esconder que ele grava: um modo sem ícone, um nome disfarçado, uma instalação escondida;
- mandar gravações, nomes ou estatísticas para fora do Mac;
- pedir outra permissão além do microfone, ou usar uma biblioteca de terceiros, sem conversar antes.

## Mudar o código

Para algo maior que um acerto pequeno, abra uma issue antes e conte a ideia. Assim ninguém trabalha à toa.

1. Instale o Xcode, faça um fork do projeto e clone.
2. Faça a mudança.
3. Rode `swift test`. Leva uns 2 minutos.
4. Rode `./install.sh` e experimente com as próprias mãos.
5. Abra o pull request. Conte o que mudou, por quê, e como você conferiu.

O `./install.sh --build-only` compila em `build/`, sem instalar. Se você já usa o Graved, o `./install.sh` troca o seu pela versão nova, e o macOS pergunta de novo sobre o microfone.

### Onde fica cada coisa

- `Sources/Nucleo`: microfone, detecção de voz, regras de começo e fim, arquivos e pastas.
- `Sources/Graved`: menu, janela, coluna das pastas e tocador.
- `Tests`: usam voz sintética e pastas temporárias. Não abrem o microfone, a não ser que você peça, nem mexem nas suas gravações.
- `App`: ícone, texto da permissão e o que vai no app além do código.

### Como é escrito

- O código e os comentários são em português. Se você não escreve em português, use inglês, e a gente acerta na revisão.
- Cada texto que aparece no app está nos dois idiomas, lado a lado: `t("Pause Recording", "Pausar gravação")`.
- Os documentos também existem nos dois: inglês na raiz, português em `docs/pt-BR`. Se você só escreve em um, avise no pull request.
- Se mudar o que o Graved faz com o microfone, o [PRIVACY.md](PRIVACY.md), a tabela do [README](README.md#o-que-ele-grava) e o texto da permissão, em `App`, mudam no mesmo pull request.

### Comandos úteis

- `swift test --filter MotorTests`: roda só um grupo de testes.
- `MICROFONE=20 swift test --filter microfoneDeVerdade`: o único teste que abre o microfone. Ouve por 20 segundos, mostra só números e o nome do app que está usando o microfone, e apaga tudo.
- `CARGA=1 swift test -c release -Xswiftc -enable-testing --scratch-path .build/carga --filter duasHorasOuvindo`: mede processador e memória.
- `swift App/icone.swift`: refaz o ícone.

Os testes desenham a janela fora da tela e deixam as fotos em `.build/fotos`. Olhe para elas quando mudar algo que aparece.

## Licença e convivência

O que você enviar é publicado com a mesma [licença MIT](../../LICENSE) do resto do projeto.

Seja gentil e vá direto ao ponto. Comentário ofensivo é apagado.
