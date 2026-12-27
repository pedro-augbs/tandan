# MA2 de mentira, para treinar. Usa a porta 30100, entao nao briga com o MA2 real (30000).
# Usuario: treino   Senha: treino
# Ele NAO prova que o MA2 real aceita os comandos.
param([int]$Porta = 30100)
$srv = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, $Porta)
$srv.Start()
Write-Host "Simulador na porta $Porta (usuario treino, senha treino). Feche a janela para sair."
$itens = @{}
while ($true) {
  if (-not $srv.Pending()) { Start-Sleep -Milliseconds 50; continue }
  $c = $srv.AcceptTcpClient()
  $f = $c.GetStream()
  $w = New-Object IO.StreamWriter($f, [Text.Encoding]::ASCII); $w.AutoFlush = $true
  $r = New-Object IO.StreamReader($f, [Text.Encoding]::ASCII)
  $ok = $false
  try {
    $w.Write("`n`e[32mSimulador grandMA2`e[0m`n`rPlease login !`n`r".Replace('`e', [string][char]27))
    while ($null -ne ($l = $r.ReadLine())) {
      $l = $l.Trim(); if (-not $l) { continue }
      if ($l -match '^Login "([^"]*)" "([^"]*)"$') {
        $ok = ($Matches[1] -eq 'treino' -and $Matches[2] -ceq 'treino')
        if ($ok) { $w.Write("Logged in as User 'treino'`n`r[Channel]>") } else { $w.Write("Error : no login`n`r") }
        continue
      }
      if (-not $ok) { $w.Write("Please login !`n`r"); continue }
      Write-Host $l
      if ($l -match '^Store (Preset \S+|Sequence \d+ Cue \S+) "([^"]+)"') { $itens[$Matches[1]] = $Matches[2]; $w.Write("Executing : $l`n`r[Channel]>") }
      elseif ($l -match '^List Preset (\d)\.(\d+)(?: Thru \d\.(\d+))?') {
        $t = $Matches[1]; $a = [int]$Matches[2]; $b = $a; if ($Matches[3]) { $b = [int]$Matches[3] }
        $achou = @($a..$b | Where-Object { $itens["Preset $t.$_"] } | ForEach-Object { "Preset $t.$_ $($itens["Preset $t.$_"])" })
        if ($achou.Count) { $w.Write(($achou -join "`n`r") + "`n`r[Channel]>") } else { $w.Write("NO OBJECTS FOUND FOR LIST`n`r[Channel]>") }
      }
      elseif ($l -match '^List (?:Cue )?Sequence (\d+)') {
        $s = $Matches[1]; $achou = @($itens.Keys | Where-Object { $_ -like "Sequence $s Cue *" } | Sort-Object | ForEach-Object { "$_ $($itens[$_])" })
        if ($achou.Count) { $w.Write(($achou -join "`n`r") + "`n`r[Channel]>") } else { $w.Write("NO OBJECTS FOUND FOR LIST`n`r[Channel]>") }
      }
      elseif ($l -match '^Copy Sequence (\d+) Cue (\d+) At Sequence (\d+) Cue (\d+) /overwrite /cueonly /noconfirm$') {
        $de = "Sequence $($Matches[1]) Cue $($Matches[2])"; $para = "Sequence $($Matches[3]) Cue $($Matches[4])"
        if ($itens[$de]) { $itens[$para] = $itens[$de]; $w.Write("Executing : $l`n`r[Channel]>") } else { $w.Write("Error #9: ILLEGAL OBJECT`n`r[Channel]>") }
      }
      elseif ($l -match '^List Group') { $w.Write("Group 1 parled`n`rGroup 2 cobs`n`rGroup 3 beam`n`rGroup 4 brute`n`rGroup 5 chao`n`rGroup 7 PL1009`n`r[Channel]>") }
      elseif ($l -match '^List Executor (\S+)$') {
        $q = $itens["Executor $($Matches[1])"]
        if ($Matches[1] -eq '1.1') { $w.Write("Exec 1.1  No.=1.1 Name=Cobs Sequence=Seq 2(2) Width=1`n`r[Channel]>") }
        elseif ($q) { $w.Write("Exec $($Matches[1])  Name=x Sequence=Seq $q(2) Width=1`n`r[Channel]>") }
        else { $w.Write("WARNING, NO OBJECTS FOUND FOR LIST`n`r[Channel]>") }
      }
      elseif ($l -match '^Assign Sequence (\d+) At Executor (\S+)$') { $itens["Executor $($Matches[2])"] = $Matches[1]; $w.Write("Executing : $l`n`r[Channel]>") }
      elseif ($l -match '^List') { $w.Write("NO OBJECTS FOUND FOR LIST`n`r[Channel]>") }
      elseif ($l -match '^Attribute "ERRO"') { $w.Write("Error #9: ILLEGAL OBJECT`n`r[Channel]>") }
      elseif ($l -match '^(ClearAll|Next|All|Group|At|Attribute|Assign|Label|Go|Off|Pause|Load)\b') { $w.Write("Executing : $l`n`r[Channel]>") }
      else { $w.Write("Error #72: COMMAND NOT EXECUTED`n`r[Channel]>") }
    }
  } catch {} finally { $c.Close() }
}
