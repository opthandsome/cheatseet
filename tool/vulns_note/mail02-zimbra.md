# MAIL02 — Zimbra 8.8.15

```text
HTTP :PORT  Zimbra 8.8.15
 └─ /zimbra/assets/login.js → <USER1>:<PASSWORD1> + knock <KNOCK_PORTS>
     └─ knock <KNOCK_PORTS> → SSH <USER1>@HOST
         └─ /etc/mail/mail.conf → <USER2>:<PASSWORD2>
             └─ SSH <USER2>@HOST → pkexec SUID → PwnKit → root
                 └─ /home/<USER1>/local.txt + /root/proof.txt
```

Chi tiết PwnKit: [CVE-2021-4034](../lpe/CVE-2021-4034-PwnKit/README.md).
