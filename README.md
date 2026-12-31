# Tandan

Monta a luz de cada música e toca junto com ela no grandMA2. Funciona no Windows.

## [Baixar o Tandan](https://github.com/pedro-augbs/tandan/releases/latest/download/Instalar-Tandan.exe)

Só precisa desse arquivo.

## 1. Instalar

1. Baixe o **Instalar-Tandan.exe** no link acima e abra.
2. Se o Windows avisar que não conhece o programa, clique em **Mais informações** e depois em **Executar assim mesmo**. O aviso aparece porque o Tandan não tem assinatura paga.
3. Se já houver músicas neste PC, o instalador pergunta qual pasta era usada **aqui**. Escolha essa pasta.
4. Abra o **Tandan** pelo atalho na área de trabalho.

Instalar de novo por cima não apaga músicas, cores nem posições.

## 2. Trazer as músicas de outro PC

**No PC que tem as músicas:**

1. Abra a lista de músicas, clicando no nome da música no alto.
2. Clique na setinha ao lado de uma música, ou em **Exportar as do culto** para levar todas da lista do culto.
3. Salve no pen drive.

**No outro PC:**

1. Abra a lista de músicas e clique em **Importar**.
2. Escolha o arquivo e confira o que vai entrar.
3. Clique em **Trazer**.

A ordem do culto não vai no arquivo. Monte de novo em **Lista do culto**.

> Nunca copie o `dados.json` de um PC para outro. As cores e posições acertadas naquele PC se perderiam.

## 3. Conectar ao MA2

1. Abra o grandMA2 onPC no mesmo computador, com uma **cópia do show**. Não use o show original.
2. No MA2, vá em **Setup > Console > Global Settings** e deixe o **Telnet** em **Login Enabled**.
3. No Tandan, clique em **Conectar ao MA2** e entre com o seu usuário e senha do MA2.

## 4. Gravar a música no MA2

Faça isso fora de culto e ensaio.

1. Faça um backup do show no MA2.
2. No Tandan, abra a música e clique em **Gravar no MA2**.
3. Marque as duas caixas de segurança.
4. Clique em **Conferir**. O Tandan olha se os números estão livres e ainda não grava nada.
5. Clique em **Gravar** e espere terminar.
6. Salve o show no MA2: **Backup > Save Show**.

A bolinha ao lado de cada música mostra como ela está:

| Bolinha | Significa |
|---|---|
| Verde | Gravada |
| Amarela | Mudou depois de gravar |
| Vazia | Falta gravar |

## 5. Tocar

1. Clique em **Ao vivo**.
2. Clique em **Tocar** junto com a música.
3. Para segurar uma parte, clique em **Repetir** ou aperte a tecla **R**. Clique de novo para seguir.
4. **Próxima** troca de parte na hora.
5. Para desligar, segure o botão **Segure para desligar a luz**.

Se o Tandan fechar no meio, a luz fica parada. Continue com o **Go** no próprio MA2.

## Mexer na luz sem música

1. Clique em **Mesa livre**, no alto.
2. Clique em **Ao vivo**.
3. Mexa nas cores, na força, nos efeitos e no movimento. A luz acompanha.
4. Clique em **Soltar a luz** para o palco voltar ao que o MA2 tinha antes.

Nada é gravado no show. Ligar ou soltar a mesa limpa o programador do MA2.

## Atualizar

Com internet, o Tandan avisa quando há versão nova. Clique em **Atualizar**. Nunca atualize em dia de culto.

Se algo piorar, abra **Mais > Cópias no computador** e clique em **Voltar para a versão** anterior.

## Treinar sem o MA2

No menu Iniciar, abra **Tandan - treinar no simulador**. O usuário e a senha são `treino`. Nada mexe na luz de verdade.

## Problemas comuns

| O que acontece | O que fazer |
|---|---|
| Não conecta ao MA2 | Veja se o MA2 está aberto neste PC e se o Telnet está em **Login Enabled** |
| A cor dos movings não muda | Acerte o valor da cor em **Mais > Meu palco** |
| A onda anda para o lado errado | Mude a **Ordem** em **Mais > Meu palco**, nos grupos do MA2 |
| A tela está lenta | Feche jogos e outros programas que usam a placa de vídeo |

## Onde ficam os arquivos

- **Programa e músicas:** pasta `Tandan` do seu usuário do Windows. As músicas ficam em `Tandan\dados`.
- **Cópias:** `Documentos\Tandan`
- **Vídeos:** `Vídeos\Tandan`

Para desinstalar, exporte as músicas e depois apague os atalhos e a pasta `Tandan`.

## Ainda falta testar na luz de verdade

A Mesa livre, as batidas e o toque do brute só foram testados no simulador. Teste antes, na cópia do show, e nunca pela primeira vez no culto.

## Para quem for mexer no código

- `app\`: a tela (`index.html`), a ponte com o MA2 (`ponte.ps1`) e o simulador.
- `fonte\`: o programa, o instalador e o `montar.ps1`, que gera os dois.
- `ponte.ps1` e `montar.ps1` ficam em ASCII. `index.html` fica em UTF-8 sem BOM.
- Trabalhe só na cópia do show. Não mexa no patch nem nos grupos.
