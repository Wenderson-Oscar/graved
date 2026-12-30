# Segurança

[English](../../SECURITY.md) · **Português (Brasil)**

## Achou uma falha?

Não abra uma issue: ela é pública. Na página do projeto no GitHub, vá em **Security** e clique em **Report a vulnerability**. Só quem mantém o projeto recebe.

Conte o que acontece e como repetir, em português ou inglês. **Não envie gravações suas nem de outras pessoas.**

É um projeto pessoal, sem prazo garantido de resposta. A correção sai só na versão mais nova.

## O que protege as suas gravações

- A pasta `~/Music/Graved` é fechada para as outras contas do Mac, a não ser que você divida essa pasta com elas.
- O app pede uma permissão só, a do microfone, e não tem código de rede.
- Ele roda com a proteção do macOS que impede outros programas de se enfiarem dentro dele para usar essa permissão (*hardened runtime*).
- No registro do macOS, que outros programas podem ler, ele escreve só mensagens técnicas: nenhum nome de arquivo, de app ou de microfone. Elas mostram, sim, a hora em que cada microfone foi aberto.
- Não há nenhuma biblioteca de terceiros: só o que já vem no macOS.

## O que ele não protege

- **As gravações não são criptografadas pelo app.** Qualquer programa aberto na sua conta consegue ler. Deixe o FileVault ligado.
- **Ele pode servir de atalho para a permissão do microfone.** Um programa da sua conta que o macOS não deixa usar o microfone consegue, mesmo assim, ler as gravações. Consegue também marcar **Gravar também conversas por perto** sem perguntar a você, e isso passa a valer quando o Graved abrir de novo. Só deixe o Graved em um Mac com programas em que você confia.
- **O app não roda isolado pelo macOS** (*sandbox*). Uma falha nele teria o mesmo alcance da sua conta.
- **A Apple não verificou este app.** Ele é compilado e assinado no seu próprio Mac. Não abra um Graved pronto que alguém mandou para você: compile a partir daqui.
- Para descobrir o nome do app que está usando o microfone, ele chama uma função interna do macOS, `responsibility_get_pid_responsible_for_pid`. A Apple pode mudar essa função a qualquer momento.

O que o app grava, onde guarda e quem consegue ouvir está em [PRIVACY.md](PRIVACY.md).
