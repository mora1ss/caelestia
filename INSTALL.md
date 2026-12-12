# Instalação do fork Caelestia

Este repositório junta num único monorepo:

- os **dotfiles** do Caelestia (Hyprland, fish, foot, fastfetch, btop, Firefox, etc.);
- o código-fonte do **caelestia-shell** em [`shell/`](shell/);
- um instalador único, [`install.sh`](install.sh), pensado para uma instalação limpa do **CachyOS sem ambiente gráfico**, correndo num TTY.

O CLI `caelestia` continua a ser instalado a partir do AUR (`caelestia-cli`), porque é um terceiro repositório do projeto original.

## Requisitos

- CachyOS (ou Arch Linux) recém-instalado, sem ambiente gráfico;
- acesso à Internet;
- um utilizador normal com `sudo` (o instalador **não** deve ser corrido como root);
- pelo menos ~5 GiB livres para compilar o shell e os pacotes do AUR;
- drivers de vídeo/rede já configurados pelo CachyOS. O instalador não instala drivers nem mexe em Secure Boot.

## Instalação

```sh
git clone https://github.com/mora1ss/caelestia.git
cd caelestia
./install.sh
```

O instalador pergunta quais componentes opcionais ativar. Para uma instalação sem perguntas:

```sh
./install.sh --yes
```

Para instalar todos os componentes opcionais:

```sh
./install.sh --components=all
```

Componentes opcionais disponíveis: `spotify`, `vscodium`, `vscode`, `zed`, `nvim`, `discord`, `todoist`, `zen`.

## Opções

| Opção | Descrição |
| --- | --- |
| `-y`, `--yes` | Não faz perguntas; usa os padrões. |
| `--components=LISTA` | Componentes opcionais separados por vírgula, ou `all`/`none`. |
| `--no-greetd` | Não configura login gráfico; a sessão é iniciada manualmente no TTY. |
| `--aur-shell` | Instala `caelestia-shell` do AUR em vez de compilar `./shell`. |
| `--update` | Atualiza o sistema, rebuilda o shell e redesploya os dotfiles. |
| `--dry-run` | Mostra o que seria feito, sem alterar o sistema. |
| `-h`, `--help` | Mostra a ajuda. |

## O que é instalado

### Pacotes

- Base: `base-devel`, `git`, `curl`, `jq`, `python`, `paru`;
- Hyprland, portais XDG, `uwsm`, `greetd`, `greetd-tuigreet`;
- dependências do shell: `quickshell-git`, `caelestia-cli`, `libcava`, `qt6-*`, `ddcutil`, `brightnessctl`, `lm_sensors`, `aubio`, `libqalculate`, `power-profiles-daemon`, fontes Material Symbols/Rubik/Cascadia, etc.;
- ferramentas e apps do manifest: fish, foot, fastfetch, btop, micro, thunar, starship, Firefox, tema GTK, Papirus, PipeWire, NetworkManager, Bluetooth, clipboard, fontes Noto, etc.;
- extras do AUR: `papirus-folders`, `python-materialyoucolor`, `qt6-m3shapes-git`, `darkly-bin`, `qtengine`, `sweet-cursors-git`, etc.;
- o PKGBUILD local `packages/caelestia-firefox-theme`.

Se o sistema já tiver outro servidor JACK (por exemplo `jack2`), o instalador
substitui-o por `pipewire-jack` durante a instalação dos pacotes. O mesmo se
aplica a `pulseaudio` → `pipewire-pulse` e `pipewire-media-session` →
`wireplumber`.

O Caelestia exige a versão **git** do Quickshell. O repositório do CachyOS tem
`noctalia-qs`, que fornece `quickshell-git` mas é um fork diferente; por isso o
instalador classifica os pacotes pelo nome exato e instala `quickshell-git`
diretamente do AUR (`paru --aur`). Se `noctalia-qs` ou `quickshell` estiverem
instalados, são substituídos.

### Configuração

- copia os dotfiles para `~/.config`, fazendo backup do que já existir em `~/.caelestia-backups/`;
- cria `~/.config/caelestia/hypr-vars.lua`, `hypr-user.lua` e `user-config.fish` se não existirem;
- gera o esquema de cores `caelestia`, aplica o wallpaper padrão e cria `~/.config/hypr/scheme/current.lua`;
- define `fish` como shell padrão;
- habilita NetworkManager, Bluetooth, power-profiles-daemon e PipeWire/WirePlumber;
- configura `sudo` sem senha apenas para `papirus-folders` e para as políticas de tema dos navegadores Chromium;
- configura `greetd` + `tuigreet` + `uwsm` para iniciar Hyprland automaticamente no login.

## Primeiro login

Com `greetd`, basta reiniciar:

```sh
sudo reboot
```

No `tuigreet`, escolhe o teu utilizador e faz login. O Hyprland arranca via `uwsm` e o shell inicia automaticamente.

Sem `greetd`:

```sh
uwsm start -e -D Hyprland hyprland.desktop
```

Ou, se preferires sem `uwsm`:

```sh
Hyprland
```

## Atualização

```sh
cd caelestia
git pull --ff-only
./install.sh --update
```

O modo `--update`:

- atualiza os pacotes do sistema;
- reinstala/atualiza os pacotes do manifest e do AUR;
- rebuilda o shell a partir de `./shell`;
- redesploya os dotfiles (os teus ficheiros em `~/.config/caelestia/` são preservados);
- roda os hooks `post_update` dos componentes.

## Personalização

Nunca edites diretamente `~/.config/hypr/` nem `~/.config/fish/`, porque serão sobrescritos nas atualizações.

Usa:

- `~/.config/caelestia/hypr-vars.lua` para variáveis do Hyprland (apps padrão, keybinds, blur, gaps, etc.);
- `~/.config/caelestia/hypr-user.lua` para configuração adicional do Hyprland;
- `~/.config/caelestia/user-config.fish` para configuração adicional do fish;
- `~/.config/caelestia/shell.json` para o shell;
- `~/.config/caelestia/cli.json` para o CLI.

## Solução de problemas

### O install parou num conflito de pacotes

O `pacman` com `--noconfirm` responde "não" aos conflitos e aborta a transação.
O instalador usa `--ask=4` para inverter essa resposta e deixar o pacman remover
o pacote em conflito. Se vires algo como:

```text
pipewire-jack e jack2 estão em conflito. Remover jack2?
```

é seguro aceitar: o Caelestia usa PipeWire também para JACK. Depois de aceitar,
volta a correr:

```sh
./install.sh
```

### O build do shell falhou

Confirma que tens espaço em disco e que os pacotes Qt/Quickshell foram instalados. Como alternativa:

```sh
./install.sh --aur-shell
```

### O greetd não aparece

Verifica:

```sh
systemctl status greetd
cat /etc/greetd/config.toml
```

E confirma que `greetd` está habilitado e que o sistema arranca em modo gráfico:

```sh
sudo systemctl enable greetd
sudo systemctl set-default graphical.target
```

### A colagem do clipboard (ydotool) não funciona

O keybind de colar o último item do clipboard usa `ydotool`, que precisa do daemon
do utilizador:

```sh
systemctl --user enable --now ydotool
```

Se ainda assim falhar, confirma que o teu utilizador tem acesso a `/dev/uinput`
(o pacote `ydotool` instala uma regra udev; pode ser necessário reiniciar).

### O shell não inicia

Confirma primeiro que estás a usar o Quickshell git, e não `noctalia-qs` ou o
`quickshell` dos repositórios:

```sh
pacman -Q quickshell-git noctalia-qs quickshell
```

Se aparecer `noctalia-qs` ou `quickshell`, remove-o e deixa o instalador
resolver:

```sh
./install.sh
```

Dentro do Hyprland, vê o log:

```sh
caelestia shell -l
```

E confirma que o Quickshell encontra a config:

```sh
qs -c caelestia -n
```

### O tema não foi aplicado

Rode novamente dentro da sessão Hyprland:

```sh
caelestia scheme set -n caelestia
```

### Atualizei e quero ver o log

```sh
cat ~/.local/state/caelestia/install.log
```

## Estrutura do repositório

```
caelestia/
├── install.sh              # instalador
├── manifest.toml           # componentes e pacotes dos dotfiles
├── hypr/ fish/ foot/ ...   # dotfiles
├── packages/               # PKGBUILD local do tema Firefox
└── shell/                  # código-fonte do caelestia-shell
```

## Créditos

Todo o trabalho original é do projeto [Caelestia](https://github.com/caelestia-dots):

- [caelestia-dots/caelestia](https://github.com/caelestia-dots/caelestia)
- [caelestia-dots/shell](https://github.com/caelestia-dots/shell)
- [caelestia-dots/cli](https://github.com/caelestia-dots/cli)

Licença: GPL-3.0-only.
