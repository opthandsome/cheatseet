# CLIENT02 — Apache OFBiz 18.12.14

```text
HTTPS :PORT  Apache OFBiz 18.12.14
 └─ MSF apache_ofbiz_forgot_password_directory_traversal → shell as ofbiz (uid=999)
     └─ /opt/ofbiz/config/lab-ops.properties → <USER>:<PASSWORD>
         └─ SSH <USER>@HOST → rbash → vi → :set shell=/bin/sh → :shell
             └─ /etc/pam-keys/root.key → /bin/su root
                 └─ /home/<USER>/local.txt + /root/proof.txt
```

Chi tiết khai thác: [CVE-2024-38856](../cves/ofbiz/CVE-2024-38856/README.md).
