# Zimbra Accounts Report / Отчёт по аккаунтам Zimbra

**EN:** Export all Zimbra accounts to TSV/CSV with account, display name, status, last login and real mailbox size (MB).

**RU:** Выгрузить все аккаунты Zimbra в TSV/CSV: аккаунт, отображаемое имя, статус, последний вход и реальный размер ящика (МБ).

---

## Output / Результат

| File / Файл | EN | RU |
|---|---|---|
| `zimbra_accounts_by_size.tsv` | Sorted by mailbox size, descending | По размеру ящика, по убыванию |
| `zimbra_accounts_by_alpha.tsv` | Sorted by account name | По имени аккаунта |
| `zimbra_accounts.csv` | UTF-8 with BOM, `;` delimiter, CRLF — opens in Excel; sorted by size | UTF-8 с BOM, разделитель `;`, CRLF — открывается в Excel; по размеру |

Columns / Столбцы: `account`, `display_name`, `status`, `last_login`, `size_mb`.

## Requirements / Требования

- Zimbra 8.8 / 9 / 10 (tested on 10.1.x). Run on the Zimbra server as **root**.
- Запускать на сервере Zimbra от имени **root**.
- `bash`, `awk`, `sort` and the MySQL client bundled with Zimbra (`/opt/zimbra/common/bin/mysql`).
- `mysql_root_password` is read via `zmlocalconfig -s` as `zimbra`. Can be overridden with `MYSQL_ROOT_PW`.
- Пароль MySQL берётся через `zmlocalconfig -s` от пользователя `zimbra`; можно задать переменной `MYSQL_ROOT_PW`.

## Install / Установка

```bash
git clone <REPO_URL> zimbra_accounts_report
cd zimbra_accounts_report
chmod +x zimbra_accounts_report.sh
```

## Usage / Использование

```bash
sudo ./zimbra_accounts_report.sh
```

Reports are written to the **current working directory**. The script only reads data; it never changes Zimbra configuration.
Отчёты создаются в **текущем каталоге**. Скрипт только читает данные и не меняет конфигурацию Zimbra.

## Notes / Примечания

- No passwords are exported / Пароли не выгружаются.
- Size is calculated from MySQL (`mail_item.size`, per mailbox group); accounts without a mailbox are reported as `0` MB.
  Размер считается по MySQL (`mail_item.size` по группам ящиков); отсутствующие ящики получают `0` МБ.
- `zimbraLastLogonTimestamp` may be missing — then `last_login` is `never`.
  Если `zimbraLastLogonTimestamp` не задан, в отчёте будет `never`.
- Execution takes some time: one MySQL query per mailbox group plus `zmprov ga` for each account.
  Время выполнения зависит от количества аккаунтов: по запросу к MySQL на группу ящиков и `zmprov ga` на аккаунт.

## License / Лицензия

Provided as-is for internal administration use / Предоставляется как есть для внутреннего администрирования.
