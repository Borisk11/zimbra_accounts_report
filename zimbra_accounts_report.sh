#!/usr/bin/env bash
# Zimbra accounts report / Отчёт по аккаунтам Zimbra
#
# EN: Exports all Zimbra accounts to TSV/CSV with: account, display name, status,
#     last login, mailbox size (MB). Mailbox size is calculated from MySQL (real quota usage).
#     Produces three files in the current directory:
#       - zimbra_accounts_by_size.tsv   (sorted by size desc)
#       - zimbra_accounts_by_alpha.tsv  (sorted by account)
#       - zimbra_accounts.csv           (UTF-8 with BOM, ";" delimiter, for Excel; sorted by size desc)
#
# RU: Выгружает все аккаунты Zimbra в TSV/CSV: аккаунт, отображаемое имя, статус,
#     последний вход, размер ящика (МБ). Размер считается по MySQL (реальное использование квоты).
#     Создаёт три файла в текущем каталоге:
#       - zimbra_accounts_by_size.tsv   (по размеру, убывание)
#       - zimbra_accounts_by_alpha.tsv  (по алфавиту)
#       - zimbra_accounts.csv           (UTF-8 с BOM, разделитель ";", для Excel; по размеру)
#
# Usage / Запуск (on Zimbra server, as root / на сервере Zimbra, от root):
#   bash zimbra_accounts_report.sh
#
# Notes / Примечания:
# - Reads mysql_root_password via `zmlocalconfig -s` as the zimbra user.
# - Accounts with no mailbox/size are reported as 0 MB; last login may be empty/"never".
# - No passwords are exported.

set -u

Z=/opt/zimbra
MYSQL=$Z/common/bin/mysql
SOCK=$Z/data/tmp/mysql/mysql.sock

PW="${MYSQL_ROOT_PW:-}"
[ -n "$PW" ] || PW=$(su - zimbra -c "zmlocalconfig -s mysql_root_password" 2>/dev/null | sed 's/^[^=]*= *//')
[ -n "$PW" ] || { echo "ERROR: cannot read mysql_root_password (run as root on a Zimbra server)" >&2; exit 1; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "Collecting accounts / Получаем список аккаунтов..." >&2
su - zimbra -c "zmprov -l gaa" 2>/dev/null > "$TMP/accounts.txt"
[ -s "$TMP/accounts.txt" ] || { echo "ERROR: no accounts returned by zmprov" >&2; exit 1; }
total=$(wc -l < "$TMP/accounts.txt")

echo "Reading zimbra.mailbox..." >&2
$MYSQL --socket="$SOCK" -u root -p"$PW" -N \
  -e "SELECT id, group_id, account_id, COALESCE(comment,'') FROM zimbra.mailbox" \
  > "$TMP/mailboxes.tsv" 2>/dev/null

echo "Calculating mailbox sizes / Считаем размеры ящиков..." >&2
: > "$TMP/mbox_size.tsv"
i=0
while IFS=$'\t' read -r mid gid accid comment; do
  i=$((i+1))
  [ $((i%25)) -eq 0 ] && echo "  sizes: $i/$total" >&2
  [ -n "$mid" ] || continue
  case "$gid" in ''|*[!0-9]*) continue;; esac
  sz=$($MYSQL --socket="$SOCK" -u root -p"$PW" -N \
    -e "SELECT COALESCE(SUM(size),0) FROM mboxgroup${gid}.mail_item WHERE mailbox_id=${mid}" 2>/dev/null)
  [ -n "$sz" ] || sz=0
  printf '%s\t%s\t%s\n' "$mid" "$comment" "$sz" >> "$TMP/mbox_size.tsv"
done < "$TMP/mailboxes.tsv"

echo "Collecting account attributes / Собираем атрибуты аккаунтов (~$total)..." >&2
: > "$TMP/rows.tsv"
n=0
while read -r acct; do
  n=$((n+1))
  [ $((n%10)) -eq 0 ] && echo "  $n/$total" >&2
  [ -n "$acct" ] || continue

  o=$(su - zimbra -c "zmprov -l ga \"$acct\" displayName displayName cn zimbraAccountStatus zimbraLastLogonTimestamp" 2>/dev/null)

  dn=$(printf '%s\n' "$o" | awk '/^displayName:/{s=$0; sub(/^displayName:[ \t]*/,"",s); gsub(/^[ \t]+|[ \t]+$/,"",s); gsub(/[ \t]{2,}/," ",s); print s; exit}')
  [ -n "$dn" ] || dn=$(printf '%s\n' "$o" | awk '/^cn:/{s=$0; sub(/^cn:[ \t]*/,"",s); gsub(/^[ \t]+|[ \t]+$/,"",s); gsub(/[ \t]{2,}/," ",s); print s; exit}')
  [ -n "$dn" ] || dn="${acct%%@*}"

  st=$(printf '%s\n' "$o" | awk '/^zimbraAccountStatus:/{s=$0; sub(/^zimbraAccountStatus:[ \t]*/,"",s); print s; exit}')
  [ -n "$st" ] || st=unknown

  ll=$(printf '%s\n' "$o" | awk '/^zimbraLastLogonTimestamp:/{s=$0; sub(/^zimbraLastLogonTimestamp:[ \t]*/,"",s); print s; exit}')
  if [ -n "$ll" ] && [ "${#ll}" -ge 14 ]; then
    ls="${ll:0:4}-${ll:4:2}-${ll:6:2} ${ll:8:2}:${ll:10:2}:${ll:12:2}"
  else
    ls="never"
  fi

  size=$(awk -F'\t' -v a="$acct" '$2==a {print $3; exit}' "$TMP/mbox_size.tsv")
  [ -n "$size" ] || size=0
  mb=$(awk -v b="$size" 'BEGIN{print int(b/1048576)}')

  printf '%s\t%s\t%s\t%s\t%d\n' "$acct" "$dn" "$st" "$ls" "$mb" >> "$TMP/rows.tsv"
done < "$TMP/accounts.txt"

hdr=$(printf 'account\tdisplay_name\tstatus\tlast_login\tsize_mb')

sort -t $'\t' -k5,5nr -k1,1 "$TMP/rows.tsv" > "$TMP/by_size.tsv"
sort -t $'\t' -k1,1 -k5,5nr "$TMP/rows.tsv" > "$TMP/by_alpha.tsv"

printf '%s\n' "$hdr" > zimbra_accounts_by_size.tsv
cat "$TMP/by_size.tsv" >> zimbra_accounts_by_size.tsv

printf '%s\n' "$hdr" > zimbra_accounts_by_alpha.tsv
cat "$TMP/by_alpha.tsv" >> zimbra_accounts_by_alpha.tsv

printf '\xEF\xBB\xBF' > zimbra_accounts.csv
printf '"%s";"%s";"%s";"%s";"%s"\r\n' \
  "account" "display_name" "status" "last_login" "size_mb" >> zimbra_accounts.csv
while IFS=$'\t' read -r acct dn st ls mb; do
  printf '"%s";"%s";"%s";"%s";"%s"\r\n' "$acct" "$dn" "$st" "$ls" "$mb" >> zimbra_accounts.csv
done < "$TMP/by_size.tsv"

echo "Done. Accounts: $n" >&2
echo "  zimbra_accounts_by_size.tsv"
echo "  zimbra_accounts_by_alpha.tsv"
echo "  zimbra_accounts.csv (Excel-friendly, sorted by size)"