# unifi-awg-proxy

Обфускация AmneziaWG для Ubiquiti UCG-Fiber через userspace UDP proxy.
Встроенный WireGuard занимается криптографией, proxy только трансформирует пакеты.

Основан на [amneziawg-mikrotik-c](https://github.com/timbrs/amneziawg-mikrotik-c) by [@timbrs](https://github.com/timbrs).

```
Клиенты сети → WireGuard (wg0) → awg-proxy (localhost) → AmneziaWG сервер
```

## Сборка

Требуется Docker.

```bash
make build
```

Результат: `output/awg-proxy` — статический aarch64 бинарник (~182K), без зависимостей.

Внутри: Docker скачивает [musl cross-compiler](https://musl.cc/) для aarch64,
клонирует [amneziawg-mikrotik-c](https://github.com/timbrs/amneziawg-mikrotik-c)
и собирает статический бинарник.

## Деплой на UCG-Fiber

### 1. Скопировать бинарник

```bash
scp output/awg-proxy root@192.168.1.1:/data/amneziawg/awg-proxy
ssh root@192.168.1.1 "chmod +x /data/amneziawg/awg-proxy"
```

### 2. Создать env файл

Все параметры обфускации берутся из конфига вашего AmneziaWG сервера
(`.conf` файл или QR-код из приложения Amnezia). Они **должны совпадать**
с серверными, иначе handshake не пройдёт.

Публичный ключ клиента вычисляется из приватного:
```bash
echo '<ПРИВАТНЫЙ_КЛЮЧ>' | wg pubkey
```

Env файл лучше создавать локально и отправлять через `scp` —
в SSH-терминале длинные строки (например I1) могут разбиваться при вставке.

#### Пример без I1 (простой)

```ini
AWG_LISTEN=:51821
AWG_REMOTE=1.2.3.4:51820
AWG_JC=4
AWG_JMIN=40
AWG_JMAX=70
AWG_S1=0
AWG_S2=0
AWG_H1=1
AWG_H2=2
AWG_H3=3
AWG_H4=4
AWG_SERVER_PUB=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=
AWG_CLIENT_PUB=BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=
AWG_LOG_LEVEL=info
```

#### Пример с I1 (cover packets)

Если в конфиге AmneziaWG есть параметр `I1 = <b 0x...>`, добавьте его в env файл.
Значение должно быть в двойных кавычках (systemd EnvironmentFile корректно их обработает):

```ini
AWG_LISTEN=:51821
AWG_REMOTE=1.2.3.4:51820
AWG_JC=3
AWG_JMIN=1
AWG_JMAX=3
AWG_S1=0
AWG_S2=0
AWG_H1=1
AWG_H2=2
AWG_H3=3
AWG_H4=4
AWG_I1="<b 0xce000000...полная_hex_строка...de2d8>"
AWG_SERVER_PUB=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=
AWG_CLIENT_PUB=BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=
AWG_LOG_LEVEL=info
```

> **Важно:** I1 — очень длинная строка (~2000+ символов). Не вставляйте её
> через терминал роутера — он разобьёт строку. Создайте файл локально и отправьте:
> ```bash
> scp server1.env root@192.168.1.1:/data/amneziawg/server1.env
> ```

#### Откуда брать значения

Из `.conf` файла AmneziaWG:

| Конфиг AWG | Env переменная |
|---|---|
| `[Peer] Endpoint` | `AWG_REMOTE` |
| `Jc` | `AWG_JC` |
| `Jmin` | `AWG_JMIN` |
| `Jmax` | `AWG_JMAX` |
| `S1` | `AWG_S1` |
| `S2` | `AWG_S2` |
| `H1` | `AWG_H1` |
| `H2` | `AWG_H2` |
| `H3` | `AWG_H3` |
| `H4` | `AWG_H4` |
| `I1` | `AWG_I1` (опционально) |
| `[Peer] PublicKey` | `AWG_SERVER_PUB` |
| `[Interface] PrivateKey` → `wg pubkey` | `AWG_CLIENT_PUB` |

`AWG_LISTEN` — любой свободный порт (`:51821`, `:51822`, ...).

### 3. Установить systemd сервис

```bash
scp scripts/awg-proxy@.service root@192.168.1.1:/etc/systemd/system/
ssh root@192.168.1.1 "systemctl daemon-reload && systemctl enable --now awg-proxy@server1"
```

### 4. Настроить WireGuard

Настроить WireGuard на UCG-Fiber (через UniFi GUI или CLI), указав peer endpoint
на локальный proxy вместо удалённого сервера:

- **Peer endpoint:** `127.0.0.1:51821`
- **Public key:** публичный ключ AmneziaWG сервера (`[Peer] PublicKey`)
- **Allowed IPs:** по потребности (например `0.0.0.0/0`)
- **Private key:** приватный ключ клиента (`[Interface] PrivateKey`)

Proxy пересылает пакеты на настоящий AmneziaWG сервер с обфускацией.

### 5. Проверка

```bash
# Proxy запущен
systemctl status awg-proxy@server1

# Proxy слушает порт
ss -ulnp | grep 51821

# WireGuard handshake проходит
wg show

# Трафик идёт
ping 10.2.0.1
```

## Ручной запуск (без systemd)

Для отладки можно запустить proxy вручную:

```bash
# Если есть I1 — сначала загрузить из файла
export AWG_I1=$(cat /tmp/awg_i1.txt)

# Запустить
AWG_LISTEN=:51821 \
AWG_REMOTE=1.2.3.4:51820 \
AWG_JC=3 AWG_JMIN=1 AWG_JMAX=3 \
AWG_S1=0 AWG_S2=0 \
AWG_H1=1 AWG_H2=2 AWG_H3=3 AWG_H4=4 \
AWG_SERVER_PUB='...' \
AWG_CLIENT_PUB='...' \
AWG_LOG_LEVEL=debug \
/data/amneziawg/awg-proxy
```

## Несколько серверов

Для каждого AmneziaWG сервера — отдельный env файл и инстанс сервиса:

```bash
scp server2.env root@192.168.1.1:/data/amneziawg/server2.env
ssh root@192.168.1.1 "systemctl enable --now awg-proxy@server2"
```

Для каждого инстанса — отдельный WireGuard peer с endpoint `127.0.0.1:<порт_proxy>`.

## Логи

```bash
journalctl -u awg-proxy@server1 -f
```

## Обновление прошивки

Бинарник `/data/amneziawg/awg-proxy` и env файлы переживают обновления прошивки (хранятся на `/data`).
Systemd сервис в `/etc/systemd/system/` может быть потерян при обновлении — скопируйте заново.
