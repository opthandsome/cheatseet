# Tìm flag `local.txt` / `proof.txt` (Linux & Windows)

> OSCP: `local.txt` là flag của user, `proof.txt` là flag của root/SYSTEM.
> Flag thường là chuỗi hex 32 ký tự; đọc được thì ghi lại hash để nộp. Chỉ làm trong lab được phép.

## 0. Vị trí hay gặp

| OS | `local.txt` | `proof.txt` |
|---|---|---|
| Linux | `/home/<user>/local.txt` | `/root/proof.txt` |
| Linux | `/var/www/html/...`, `/opt/...`, `/srv/...` | `/root/...`, `/var/www/...` |
| Windows | `C:\Users\<user>\Desktop\local.txt` | `C:\Users\Administrator\Desktop\proof.txt` |
| Windows | `C:\Users\<user>\local.txt` | `C:\proof.txt`, `C:\inetpub\wwwroot\...` |

## 1. Linux

### 1.1 Tìm toàn bộ (chuẩn)

```bash
find / -type f \( -name local.txt -o -name proof.txt \) 2>/dev/null
```

### 1.2 Bỏ qua `/proc`, `/sys`, `/dev` (nhanh hơn)

```bash
find / \( -path /proc -o -path /sys -o -path /dev \) -prune -o \
  -type f \( -name local.txt -o -name proof.txt \) -print 2>/dev/null
```

### 1.3 Ưu tiên thư mục hay chứa flag

```bash
find /home /root /var/www /opt /srv /tmp -type f \
  \( -name local.txt -o -name proof.txt \) 2>/dev/null
```

### 1.4 `locate` (nếu có, có thể cần `sudo updatedb`)

```bash
locate -b '\local.txt'
locate -b '\proof.txt'
```

### 1.5 Đọc flag

```bash
cat /home/*/local.txt /root/proof.txt 2>/dev/null
```

Hoặc đọc trực tiếp từ kết quả `find`:

```bash
find / -type f \( -name local.txt -o -name proof.txt \) -exec cat {} + 2>/dev/null
```

## 2. Windows

### 2.1 cmd — `where` (nhanh, có sẵn từ Vista)

```cmd
where /r C:\ local.txt
where /r C:\ proof.txt
```

### 2.2 cmd — `dir` (kèm file ẩn/hệ thống)

```cmd
dir /s /b /a C:\local.txt
dir /s /b /a C:\proof.txt
```

> Trong PowerShell, `where` là alias của `Where-Object` → phải dùng `where.exe /r C:\ local.txt`
> hoặc `cmd /c "where /r C:\ local.txt"`. Tương tự, `dir /s /b` chỉ chạy đúng trong `cmd.exe`.

### 2.3 PowerShell — `Get-ChildItem`

```powershell
Get-ChildItem -Path C:\ -Recurse -Force -ErrorAction SilentlyContinue `
  -Include local.txt,proof.txt | Select-Object -ExpandProperty FullName
```

Nhanh hơn (giới hạn thư mục hay chứa flag):

```powershell
Get-ChildItem C:\Users,C:\inetpub,C:\ProgramData,C:\Temp -Recurse -Force `
  -ErrorAction SilentlyContinue -Filter *.txt |
  Where-Object { $_.Name -match '^(local|proof)\.txt$' } |
  Select-Object -ExpandProperty FullName
```

### 2.4 Đọc flag

```cmd
type C:\Users\<user>\Desktop\local.txt
type C:\Users\Administrator\Desktop\proof.txt
```

PowerShell:

```powershell
Get-Content C:\Users\<user>\Desktop\local.txt
```

### 2.5 Meterpreter

```text
search -f local.txt -d C:\
search -f proof.txt -d C:\
```

Đọc file tìm được:

```text
cat "C:\Users\<user>\Desktop\local.txt"
```

## 3. Lưu ý

- Windows: `where /r C:\` quét toàn ổ có thể rất chậm; ưu tiên `C:\Users`, `C:\inetpub`, `C:\ProgramData`, `C:\Temp` trước.
- Linux: `find /` bỏ qua `/proc`, `/sys`, `/dev`; nếu vẫn chậm, chạy từng thư mục ở mục 1.3.
- `local.txt` thường đọc được với shell user; `proof.txt` cần root/SYSTEM — chưa đọc được thì leo quyền trước.
- Tìm thấy file nhưng không đọc được: kiểm tra quyền bằng `ls -la` (Linux) hoặc `icacls` (Windows).
