# Monitor LetoDBf

Aplicativo HwGUI para acompanhar um servidor LetoDBf pela bandeja do
Windows ou do KDE. O gráfico mostra as taxas de entrada e saída calculadas
dos contadores acumulados que o servidor já oferece pelo protocolo de
gerenciamento.

O monitor consulta apenas essas estatísticas, por padrão a cada 10 segundos.
Não enumera conexões, tabelas ou arquivos, e não grava amostras no servidor.
As taxas representam os bytes contabilizados pelo LetoDBf, não os bytes de
todas as interfaces de rede da máquina.

## Compilação

Defina `HWGUI_DIR` para a instalação/checkout da HwGUI e compile:

```sh
hbmk2 monitor.hbp
```

No Linux, use uma HwGUI compilada com o backend GTK4. No Windows, o projeto
usa a HwGUI WinAPI.

## Execução

```sh
../../bin/leto_monitor [servidor:porta] [intervalo-em-segundos] [usuário] [senha]
../../bin/leto_monitor 192.168.1.20:2812 10 monitor senha
```

O intervalo mínimo aceito é 5 segundos. Ao clicar no ícone da bandeja, a
janela aparece ou é ocultada. Fechar a janela a mantém em execução na bandeja.

## Plasmoid KDE Plasma 6

`plasmoid/` contém o widget para o painel do KDE. Um gráfico pequeno de
download e upload permanece visível no painel e é atualizado em cada consulta;
clicar nele abre o gráfico ampliado. Ele consulta apenas os contadores
acumulados de gerenciamento e mantém até 60 amostras em memória.
O intervalo padrão é 10 segundos (mínimo de 5 segundos).

Compile o auxiliar Harbour e instale-o em um diretório do `PATH`:

```sh
hbmk2 query.hbp
install -Dm755 ../../bin/leto_monitor_query ~/.local/bin/leto_monitor_query
```

Instale o Plasmoid para o usuário:

```sh
kpackagetool6 --type Plasma/Applet --install plasmoid
```

Adicione “Monitor LetoDBf” ao painel. Nas configurações do widget, informe o
servidor, o intervalo e, se necessário, o caminho completo de
`leto_monitor_query`. O auxiliar aceita endereço e porta; a conexão segue a
mesma permissão de gerenciamento configurada no servidor. Para validar durante
o desenvolvimento, use `plasmoidviewer -a plasmoid`.
