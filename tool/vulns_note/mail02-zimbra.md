# MAIL02 — Zimbra 8.8.15

```text
1. HTTP :PORT Zimbra 8.8.15
2. /zimbra/assets/login.js → <USER1>:<PASSWORD1> + knock <KNOCK_PORTS>
3. knock <KNOCK_PORTS> → SSH <USER1>@HOST
4. /etc/mail/mail.conf → <USER2>:<PASSWORD2>
5. SSH <USER2>@HOST → pkexec SUID → PwnKit → root
6. /home/<USER1>/local.txt + /root/proof.txt
```

Chi tiết PwnKit: [CVE-2021-4034](../lpe/CVE-2021-4034-PwnKit/README.md).
