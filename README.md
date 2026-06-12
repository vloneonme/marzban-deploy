# Marzban — автоматическая раскатка через Ansible

Полностью автоматизированная установка [Marzban](https://github.com/Gozargah/Marzban)
на **голый хост Ubuntu**. Плейбук сам ставит Docker, поднимает MariaDB + Marzban,
генерирует Reality-ключи на ноде, выпускает self-signed TLS-сертификат, создаёт
sudo-админа панели и настраивает firewall.

## Что разворачивается

| Компонент            | Деталь                                                                    |
|----------------------|---------------------------------------------------------------------------|
| **Docker Engine**    | Из официального репозитория Docker + Compose plugin                       |
| **Marzban**          | Контейнер `gozargah/marzban:latest`, Uvicorn слушает только `127.0.0.1`   |
| **Nginx (proxy)**    | Наружу отдаёт **только** подписку (`/sub/`), остальное → 404 (self-signed)|
| **MariaDB**          | Отдельный контейнер, слушает только `127.0.0.1`                           |
| **Xray**             | VLESS + Reality, ключи генерируются на ноде                               |
| **Firewall**         | UFW: SSH + порт подписки + Xray-инбаунды (порт панели НЕ открыт)          |
| **Базовая гигиена**  | apt-обновления, unattended security upgrades, синхронизация времени      |
| **Админ панели**     | Создаётся автоматически из секретов (Ansible Vault)                       |

> **Доступ к панели закрыт извне.** Marzban слушает только `127.0.0.1`, наружу
> через Nginx выставлена только подписка. В админку заходят через SSH-туннель.
> TLS подписки — самоподписанный (доступ по IP, без домена).

## Требования (на вашей машине)

- Ansible 2.15+ (`pipx install ansible` или `pip install ansible`)
- SSH-доступ к хосту под `root` по ключу
- Сам хост: чистая Ubuntu (20.04 / 22.04 / 24.04)

## Быстрый старт

```bash
# 1. Поставить коллекции
make deps                # = ansible-galaxy collection install -r requirements.yml

# 2. Указать IP хоста и путь к SSH-ключу
$EDITOR inventory/hosts.yml      # ansible_host: <IP>, ansible_ssh_private_key_file

# 3. Создать и зашифровать секреты
cp group_vars/all/vault.yml.example group_vars/all/vault.yml
$EDITOR group_vars/all/vault.yml      # задать логин/пароли (см. ниже)
ansible-vault encrypt group_vars/all/vault.yml

# 4. Проверить связь
make ping

# 5. Раскатать
make deploy              # = ansible-playbook site.yml --ask-vault-pass
```

Сгенерировать стойкие URL-безопасные пароли:

```bash
openssl rand -base64 30 | tr -d '/+=' | head -c 32; echo
```

## После установки

В конце прогона плейбук выводит сводку с адресами и Reality public key / shortId.

### Доступ к панели (только через SSH-туннель)

Панель наружу закрыта. Откройте туннель со своей машины:

```bash
ssh -L 8000:127.0.0.1:8000 root@<IP>
```

и зайдите в браузере на `http://localhost:8000/dashboard/` (логин/пароль — из
vault). Создавайте пользователей — Marzban сам подставит клиентов в
Reality-инбаунды и сгенерирует ссылки подписки.

### Подписка (доступна по IP)

Ссылки подписки отдаёт Nginx по адресу `https://<IP>:8443/sub/<token>`
(порт — `marzban_subscription_port`). Сертификат самоподписанный.

## Конфигурация

- **Порты / инбаунды Xray, цели маскировки (`dest`, `serverNames`)** —
  [group_vars/all/vars.yml](group_vars/all/vars.yml). Любой добавленный порт
  автоматически открывается в UFW.
- **Порт панели** — `marzban_dashboard_port` (по умолчанию `8000`, слушает
  только `127.0.0.1`, в firewall НЕ открывается).
- **Порт подписки** — `marzban_subscription_port` (по умолчанию `8443`,
  открыт наружу через Nginx). Не должен совпадать с портами Xray.
- **Секреты** (логин/пароль админа, пароли БД) — зашифрованный
  `group_vars/all/vault.yml`.

## Идемпотентность и повторные запуски

`make deploy` можно запускать сколько угодно раз:

- Reality-ключи и shortIds **генерируются один раз** и кэшируются в
  `/var/lib/marzban/.reality_keys.json` — повторные прогоны их **не меняют**
  (уже выданные клиенты продолжают работать).
- TLS-сертификат не перевыпускается, если уже существует.
- Изменили инбаунды/порты в `vars.yml` → плейбук обновит `xray_config.json`,
  откроет новые порты и перезапустит только контейнер Marzban.

## Структура

```
site.yml                     # точка входа, порядок ролей
inventory/hosts.yml          # IP хоста, SSH-параметры
group_vars/all/vars.yml      # несекретные переменные
group_vars/all/vault.yml     # секреты (зашифровано ansible-vault)
roles/
  common/    # базовые пакеты, обновления, время
  docker/    # Docker Engine + Compose из офиц. репозитория
  firewall/  # UFW
  marzban/   # MariaDB + Marzban, Reality-ключи, TLS, админ
```

## Бэкап

Всё состояние — в `/var/lib/marzban` на хосте (БД MariaDB, `xray_config.json`,
сертификаты, кэш ключей). Достаточно бэкапить эту директорию.
