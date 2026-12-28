# Tandan - ponte entre a tela (navegador) e o grandMA2 (Telnet).
# MANTENHA ESTE ARQUIVO EM ASCII (sem acentos).
# So aceita os comandos da lista $Permitidos. Apagar, patch e grupos ficam de fora.
param(
  [int]$PortaMA = 30000,
  [int]$PortaWeb = 8787,
  [switch]$SemNavegador,
  [switch]$Plugin,
  [string]$VersaoMA = '3.9.63',
  [string]$PastaPlugins = '',
  [int]$SlotPlugin = 900,
  [string]$PastaVideos = (Join-Path ([Environment]::GetFolderPath('MyVideos')) 'Tandan'),
  [string]$PastaSalvos = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Tandan'),
  [string]$PastaDados = '',
  [switch]$Aplicativo
)
$ErrorActionPreference = 'Stop'
$pasta = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $PastaDados) { $PastaDados = $pasta }
[void][IO.Directory]::CreateDirectory($PastaDados)
$script:cli = $null
$script:fluxo = $null
$script:logado = $false
# Modo plugin (experimental): so com o MA2 onPC neste computador.
if (-not $PastaPlugins) {
  $u = Get-ChildItem (Join-Path $env:ProgramData 'MA Lighting Technologies\grandma') -Directory -Filter 'gma2_V_*' -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -Last 1
  if ($u) { $PastaPlugins = Join-Path $u.FullName 'plugins' }
}
$usaPlugin = $Plugin -and $PortaMA -eq 30000 -and $PastaPlugins -and (Test-Path -LiteralPath $PastaPlugins)
if ($Plugin) { Write-Host "Modo plugin: $usaPlugin (pasta: $PastaPlugins)" }

$num = '-?\d{1,4}(\.\d{1,3})?'
$nome = '"[A-Za-z0-9 _\-]{1,40}"'
# Presets e sequencias: so de 100 para cima, para proteger os que ja existem.
$alto = '[1-9]\d{2,3}'
$Leitura = @(
  '^List (Group|Attribute|FixtureType|EffectForm|Form|Effect)$',
  '^List (Group|Effect) \d{1,4}( Thru \d{1,4})?$',
  '^List Preset [24]\.\d{1,4}( Thru [24]\.\d{1,4})?$',
  '^List Sequence \d{1,4}$',
  '^List Cue Sequence \d{1,4}$',
  '^List Executor \d{1,3}\.\d{1,3}$'
)
$Programador = @(
  '^(ClearAll|Next|All)$',
  '^Group \d{1,4}( \+ \d{1,4})*$',
  "^At $num$",
  '^At Preset [24]\.\d{1,4}$',
  "^Attribute `"[A-Z0-9_]{2,30}`" At $num( Thru $num)?$",
  "^Attribute `"[A-Z0-9_]{2,30}`" At Effect(Form|BPM|Low|High|Phase) $num( Thru $num)?$"
)
$Gravacao = @(
  "^Store Preset [24]\.$alto $nome /(global|selective) /overwrite /noconfirm$",
  "^Store Sequence $alto Cue \d{1,3}(\.\d{1,2})? $nome /overwrite /noconfirm$",
  "^Copy Sequence ($alto) Cue \d{1,3} At Sequence \1 Cue \d{1,3} /overwrite /cueonly /noconfirm$",
  "^Assign (Fade|OutFade) \d{1,3}(\.\d{1,2})? Sequence $alto Cue \d{1,3}(\.\d{1,2})?$",
  "^Assign Sequence $alto Cue \d{1,3}(\.\d{1,2})? /trig=(go|time /trigtime=\d{1,4}(\.\d{1,2})?)$",
  "^Label Sequence $alto $nome$",
  "^Label Sequence $alto Cue \d{1,3} $nome$",
  "^Assign Sequence $alto At Executor \d{1,3}\.\d{1,3}$"
)
# Tocar e desligar: so em executor que tenha sequencia do Luz Facil (100 ou mais).
$Tocar = @('^(Go|Off|Pause On|Pause Off|Load Cue \d{1,3}) Executor \d{1,3}\.\d{1,3}$')
function Test-Lista($cmd, $lista) {
  if ($cmd -isnot [string] -or $cmd -match '[\r\n;]') { return $false }
  foreach ($r in $lista) { if ($cmd -cmatch $r) { return $true } }
  return $false
}

function Close-MA {
  if ($script:cli) { try { $script:cli.Close() } catch {} }
  $script:cli = $null; $script:fluxo = $null; $script:logado = $false
}
# Le ate o MA2 ficar quieto por $quieto ms (ou estourar $max ms).
# Com $rapido, se a resposta ja terminou no sinal de pronto "[...]>", espera so mais um pouco.
function Read-MA([int]$max = 1500, [int]$quieto = 120, [bool]$rapido = $false) {
  $sb = New-Object Text.StringBuilder
  $buf = New-Object byte[] 16384
  $t = [Diagnostics.Stopwatch]::StartNew()
  $ultimo = -1; $espera = $quieto
  while ($t.ElapsedMilliseconds -lt $max) {
    if ($script:fluxo.DataAvailable) {
      $n = $script:fluxo.Read($buf, 0, $buf.Length)
      if ($n -le 0) { throw 'O MA2 fechou a conexao.' }
      [void]$sb.Append([Text.Encoding]::GetEncoding(28591).GetString($buf, 0, $n))
      $ultimo = $t.ElapsedMilliseconds
      $espera = $quieto
      if ($rapido -and $sb.ToString() -match '\]>\s*$') { $espera = 25 }
    } else {
      if ($ultimo -ge 0 -and ($t.ElapsedMilliseconds - $ultimo) -ge $espera) { break }
      Start-Sleep -Milliseconds 10
    }
  }
  $x = $sb.ToString() -replace "\x1b\[[0-9;?]*[A-Za-z]", ''
  $x = $x -replace "[^\x09\x0A\x20-\x7E\xA0-\xFF]", ''
  return $x.Trim()
}
function Send-MA([string]$cmd, [int]$max = 1500, [bool]$rapido = $false) {
  $b = [Text.Encoding]::ASCII.GetBytes($cmd + "`r`n")
  $script:fluxo.Write($b, 0, $b.Length)
  return (Read-MA $max 120 $rapido)
}
function Test-Erro([string]$r) {
  return ($r -match '(?i)\berror\b|illegal|unknown command|please login|remote commandline disabled|not allowed|no rights')
}

function Connect-MA($usuario, $senha) {
  if ("$usuario" -notmatch '^[^"\r\n]{1,40}$' -or "$senha" -match '["\r\n]') { return @{ ok = $false; msg = 'Usuario ou senha com caractere invalido.' } }
  Close-MA
  try {
    $script:cli = New-Object Net.Sockets.TcpClient
    $a = $script:cli.BeginConnect('127.0.0.1', $PortaMA, $null, $null)
    if (-not $a.AsyncWaitHandle.WaitOne(2000)) { throw 'tempo esgotado' }
    $script:cli.EndConnect($a)
    $script:fluxo = $script:cli.GetStream()
  } catch { Close-MA; return @{ ok = $false; msg = "Nao achei o MA2 na porta $PortaMA. Ele esta aberto?" } }
  try {
    $ola = Read-MA 1200 250
    if ($ola -match '(?i)disabled') { Close-MA; return @{ ok = $false; msg = 'O MA2 esta com o Telnet desligado. Ligue em Setup > Console > Global Settings > Telnet > Login Enabled.'; resposta = $ola } }
    $r = Send-MA ('Login "' + $usuario + '" "' + $senha + '"') 2000
    if ($senha) { $r = $r.Replace($senha, '***') }
    if ($r -match '(?i)no login|wrong|denied|error|disabled') { Close-MA; return @{ ok = $false; msg = 'O MA2 recusou o login.'; resposta = $r } }
    # Prova real: um comando que so le.
    $p = Send-MA 'List Group 1' 2000
    if ((-not $p) -or (Test-Erro $p)) { Close-MA; return @{ ok = $false; msg = 'O login nao foi aceito (o MA2 nao respondeu a um comando de leitura).'; resposta = ($r + "`n" + $p) } }
    $script:logado = $true
    return @{ ok = $true; msg = 'Conectado.'; resposta = ($r + "`n" + $p) }
  } catch { $m = "$($_.Exception.Message)"; Close-MA; return @{ ok = $false; msg = "Falha: $m" } }
}

# Gravacao em bloco: manda varios comandos juntos e conta os sinais de pronto "[...]>", um por comando.
# O Store so sai depois que TUDO antes dele foi confirmado, entao uma cue nunca e gravada pela metade.
# Qualquer coisa diferente do esperado devolve refazer: a tela repete o bloco do ClearAll, um comando por vez.
function Read-Prontos([int]$n) {
  $sb = New-Object Text.StringBuilder; $buf = New-Object byte[] 65536
  while ($true) {
    if (-not $script:cli.Client.Poll(2000000, [Net.Sockets.SelectMode]::SelectRead)) { return $null }
    $k = $script:fluxo.Read($buf, 0, $buf.Length)
    if ($k -le 0) { throw 'O MA2 fechou a conexao.' }
    [void]$sb.Append([Text.Encoding]::GetEncoding(28591).GetString($buf, 0, $k))
    $x = $sb.ToString() -replace "\x1b\[[0-9;?]*[A-Za-z]", ''
    $q = [regex]::Matches($x, '\[[^\[\]\r\n]{1,60}\]>').Count
    $script:cru = $x
    if ($q -gt $n) { return $null }
    if ($q -eq $n -and $x -match '\]>\s*$') { return $x }
  }
}
# Guarda as 5 primeiras respostas estranhas, para ajustar depois. Login e senha nunca passam por aqui.
$script:diag = 0; $script:cru = ''
function Write-Diag($mandou, $n, $veio) {
  if ($script:diag -ge 5) { return }; $script:diag++
  try { [IO.File]::AppendAllText((Join-Path $PastaDados 'diagnostico.txt'), ('=== ' + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + " esperava $n respostas`r`n" + $mandou + "--- veio:`r`n" + $veio + "`r`n")) } catch {}
}
function Invoke-Rapido($lista) {
  $feito = 0; $i = 0
  try {
    if ($script:fluxo.DataAvailable) { [void](Read-MA 3000 600) }
    while ($i -lt $lista.Count) {
      $sb = New-Object Text.StringBuilder; $n = 0
      while ($i -lt $lista.Count -and $n -lt 40 -and $sb.Length -lt 900) {
        if ($n -gt 0 -and $lista[$i].StartsWith('Store ')) { break }
        [void]$sb.Append($lista[$i]).Append("`r`n"); $n++; $i++
      }
      # Resposta sobrando do pedaco anterior: a conta nao fecha.
      if ($script:fluxo.DataAvailable) { $r = $null } else {
        $b = [Text.Encoding]::ASCII.GetBytes($sb.ToString()); $script:cru = ''; $script:fluxo.Write($b, 0, $b.Length)
        $r = Read-Prontos $n
      }
      if ($null -eq $r -or (Test-Erro $r)) { $resto = Read-MA 3000 600; Write-Diag $sb.ToString() $n ("$($script:cru)" + "`n--- depois:`n" + $resto); return @{ ok = $false; refazer = $true; msg = 'Refazendo devagar.'; itens = @() } }
      $feito += $n
    }
    # No fim do bloco espera o silencio, para nenhum erro atrasado escapar.
    if ($script:cli.Client.Poll(30000, [Net.Sockets.SelectMode]::SelectRead)) { [void](Read-MA 3000 600); return @{ ok = $false; refazer = $true; msg = 'Refazendo devagar.'; itens = @() } }
  } catch { Close-MA; return @{ ok = $false; msg = 'A conexao com o MA2 caiu.'; itens = @() } }
  return @{ ok = $true; msg = 'Pronto.'; feito = $feito; itens = @() }
}

# Escreve um plugin Lua com os comandos (ja conferidos pela lista), importa e roda dentro do MA2.
function Invoke-Plugin($lista) {
  try {
    $slot = Send-MA "List Plugin $SlotPlugin" 2000
    if ($slot -notmatch '(?i)NO OBJECTS|LuzFacil') { Write-Host "Plugin $SlotPlugin ocupado ou resposta inesperada: $slot"; return @{ ok = $false; refazer = $true; itens = @() } }
    $marca = [guid]::NewGuid().ToString('N')
    $ok = Join-Path $PastaPlugins 'luzfacil_ok.txt'
    $linhas = ($lista | ForEach-Object { "[==[$_]==]," }) -join "`n"
    $lua = "local c = {`n$linhas`n}`nreturn function()`n  for i = 1, #c do`n    gma.cmd(c[i])`n    if i % 50 == 0 then gma.sleep(0.01) end`n  end`n  local f = io.open([==[$ok]==], 'w')`n  f:write('$marca')`n  f:close()`nend`n"
    $xml = '<?xml version="1.0" encoding="utf-8"?>' + "`n" + '<MA xmlns="http://schemas.malighting.de/grandma2/xml/MA" major_vers="' + ($VersaoMA.Split('.')[0]) + '" minor_vers="' + ($VersaoMA.Split('.')[1]) + '" stream_vers="' + ($VersaoMA.Split('.')[2]) + '"><Plugin index="0" execute_on_load="0" name="LuzFacil" luafile="luzfacil.lua" /></MA>'
    [IO.File]::WriteAllText((Join-Path $PastaPlugins 'luzfacil.lua'), $lua, [Text.Encoding]::ASCII)
    [IO.File]::WriteAllText((Join-Path $PastaPlugins 'luzfacil.xml'), $xml, (New-Object Text.UTF8Encoding $false))
    $t = [Diagnostics.Stopwatch]::StartNew()
    $r = Send-MA "Import `"luzfacil`" At Plugin $SlotPlugin /o /nc" 5000
    if (Test-Erro $r) { Write-Host "Import recusado: $r"; return @{ ok = $false; refazer = $true; itens = @() } }
    $r = Send-MA "Plugin $SlotPlugin" 3000
    $limite = 30000 + 50 * $lista.Count
    while (-not ((Test-Path -LiteralPath $ok) -and ([IO.File]::ReadAllText($ok) -eq $marca))) {
      # Sem confirmacao nao refaz: o plugin pode ainda estar rodando.
      if ($t.ElapsedMilliseconds -gt $limite) { return @{ ok = $false; msg = 'O plugin nao confirmou. Veja o MA2 e abra sem -Plugin.'; itens = @() } }
      # Vai lendo o Telnet para a resposta nao acumular.
      if ($script:fluxo.DataAvailable) { $r += Read-MA 500 50 } else { Start-Sleep -Milliseconds 50 }
    }
    Start-Sleep -Milliseconds 200
    if ($script:fluxo.DataAvailable) { $r += Read-MA 3000 600 }
    Write-Host ("Plugin: {0} comandos em {1:n1} s" -f $lista.Count, $t.Elapsed.TotalSeconds)
    if (Test-Erro $r) { Write-Diag 'plugin' $lista.Count $r; return @{ ok = $false; refazer = $true; itens = @() } }
    return @{ ok = $true; msg = 'Pronto.'; itens = @() }
  } catch { Write-Host "Plugin: $($_.Exception.Message)"; return @{ ok = $false; refazer = $true; itens = @() } }
}

# Mesa livre: so programador, nada de gravar nem de executor. Vai tudo junto; se a conta nao fechar, um por vez.
$script:mesaFalhas = 0
function Invoke-Mesa($comandos) {
  $lista = @($comandos)
  if ($lista.Count -eq 0 -or $lista.Count -gt 400) { return @{ ok = $false; msg = 'Lista de comandos vazia ou grande demais.' } }
  foreach ($c in $lista) { if (-not (Test-Lista $c $Programador)) { return @{ ok = $false; msg = "Comando bloqueado pela ponte: $c" } } }
  if (-not $script:logado) { return @{ ok = $false; msg = 'Conecte ao MA2 primeiro.' } }
  if ($script:mesaFalhas -lt 2) {
    $r = Invoke-Rapido $lista
    if (-not $r.refazer) { return $r }
    $script:mesaFalhas++
  }
  foreach ($c in $lista) {
    try { $r = Send-MA $c 1500 $true } catch { Close-MA; return @{ ok = $false; msg = 'A conexao com o MA2 caiu.' } }
    if (Test-Erro $r) { return @{ ok = $false; msg = "O MA2 recusou: $c" } }
  }
  return @{ ok = $true; msg = 'Pronto.' }
}

function Invoke-Lote($comandos, $gravar, $bloco) {
  $lista = @($comandos)
  if ($lista.Count -eq 0 -or $lista.Count -gt $(if ($bloco) { 3000 } else { 300 })) { return @{ ok = $false; msg = 'Lista de comandos vazia ou grande demais.'; itens = @() } }
  # Confere TUDO antes de mandar o primeiro.
  foreach ($c in $lista) {
    if ((Test-Lista $c $Leitura) -or (Test-Lista $c $Programador) -or (Test-Lista $c $Tocar)) { continue }
    if (Test-Lista $c $Gravacao) {
      if ($gravar) { continue }
      return @{ ok = $false; msg = "Gravacao sem confirmacao: $c"; itens = @() }
    }
    return @{ ok = $false; msg = "Comando bloqueado pela ponte: $c"; itens = @() }
  }
  if (-not $script:logado) { return @{ ok = $false; msg = 'Conecte ao MA2 primeiro.'; itens = @() } }
  if ($bloco -and $gravar) {
    # So programador e gravacao vao em bloco. Leitura, tocar e executor continuam um por vez.
    if (@($lista | Where-Object { $_ -cmatch '^(List|Go|Off|Pause|Load) | At Executor ' }).Count) { return @{ ok = $false; refazer = $true; msg = 'Um por vez.'; itens = @() } }
    if ($usaPlugin) { return (Invoke-Plugin $lista) }
    return (Invoke-Rapido $lista)
  }
  $itens = @(); $visto = @{}; $i = 0
  foreach ($c in $lista) {
    # Antes de usar um executor, ve no MA2 de quem ele e.
    if ($c -cmatch '^(Go|Off|Pause On|Pause Off|Load Cue \d+|Assign Sequence \d+ At) Executor (\d+\.\d+)$') {
      $acao = $Matches[1]; $ex = $Matches[2]
      try { if ($visto[$ex] -and $acao -notlike 'Assign*') { $dono = $visto[$ex] } else { $dono = Send-MA "List Executor $ex"; $visto[$ex] = $dono } } catch { Close-MA; return @{ ok = $false; msg = 'A conexao com o MA2 caiu.'; itens = $itens } }
      $meu = $dono -match 'Sequence=Seq [1-9]\d{2,3}\('
      $vazio = $dono -match 'NO OBJECTS FOUND'
      if (-not ($meu -or ($vazio -and $acao -like 'Assign*'))) {
        if ($vazio) { $m = "O executor $ex esta vazio. Grave a musica primeiro." } else { $m = "O executor $ex ja e seu, nao vou mexer nele. Escolha outro." }
        return @{ ok = $false; msg = $m; itens = $itens }
      }
    }
    # Leitura, tocar e o ultimo de cada lote esperam o silencio completo, para nenhum erro escapar.
    $i++
    $rapido = $gravar -and $i -lt $lista.Count -and -not ((Test-Lista $c $Leitura) -or (Test-Lista $c $Tocar))
    try { $r = Send-MA $c 1500 $rapido } catch { Close-MA; return @{ ok = $false; msg = 'A conexao com o MA2 caiu.'; itens = $itens } }
    $e = Test-Erro $r
    $itens += @{ cmd = $c; resposta = $r; erro = $e }
    if ($e) { return @{ ok = $false; msg = "O MA2 recusou: $c"; itens = $itens } }
  }
  return @{ ok = $true; msg = 'Pronto.'; itens = $itens }
}

# Nome simples, sem pasta. Nunca grava por cima: se ja existir, poe (2), (3)...
function Get-NomeOk($nome, $tipo) { return ("$nome" -cmatch "^[A-Za-z0-9][A-Za-z0-9 _\-\(\)]{0,90}\.$tipo`$") }
function Get-Livre($dir, $nome) {
  [void][IO.Directory]::CreateDirectory($dir)
  $b = [IO.Path]::GetFileNameWithoutExtension($nome); $x = [IO.Path]::GetExtension($nome); $k = 1; $c = Join-Path $dir $nome
  while (Test-Path -LiteralPath $c) { $k++; $c = Join-Path $dir "$b ($k)$x" }
  return $c
}

function Send-Resposta($ctx, [int]$cod, [string]$tipo, [byte[]]$bytes) {
  $s = $ctx.Response
  $s.StatusCode = $cod; $s.ContentType = $tipo
  $s.Headers['Cache-Control'] = 'no-store'
  $s.Headers['X-Frame-Options'] = 'DENY'
  $s.ContentLength64 = $bytes.Length
  if ($ctx.Request.HttpMethod -ne 'HEAD') { $s.OutputStream.Write($bytes, 0, $bytes.Length) }
  $s.Close()
}
# Marca de quando o dados.json foi gravado: serve para uma aba antiga nao salvar por cima de outra.
function Get-Versao { $a = Join-Path $PastaDados 'dados.json'; if (Test-Path -LiteralPath $a) { return "$([IO.File]::GetLastWriteTimeUtc($a).Ticks)" }; return '' }
function Send-Json($ctx, [int]$cod, $obj) {
  $j = ConvertTo-Json $obj -Depth 6 -Compress
  Send-Resposta $ctx $cod 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes($j))
}

# Usuario e senha do MA2: so se a pessoa pedir. Quem protege e o Windows (DPAPI): so abre neste PC, neste usuario.
Add-Type -AssemblyName System.Security
$arqEntrada = Join-Path $PastaDados "entrada_$PortaMA.bin"
$sal = [Text.Encoding]::ASCII.GetBytes('Tandan')
function Save-Entrada($u, $s) {
  $j = ConvertTo-Json @{ u = "$u"; s = "$s" } -Compress
  [IO.File]::WriteAllBytes($arqEntrada, [Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::UTF8.GetBytes($j), $sal, 'CurrentUser'))
}
function Read-Entrada {
  try { return ([Text.Encoding]::UTF8.GetString([Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($arqEntrada), $sal, 'CurrentUser')) | ConvertFrom-Json) } catch { return $null }
}

# Versao do programa e troca de versao. So baixa do endereco escrito no versao.json deste PC.
$Trocaveis = 'index.html', 'ponte.ps1', 'simulador.ps1'
function Read-VersaoApp($dir) { try { return ([IO.File]::ReadAllText((Join-Path $dir 'versao.json')) | ConvertFrom-Json) } catch { return $null } }
$script:verLocal = Read-VersaoApp $pasta
function Get-Soma([byte[]]$b) { $h = [Security.Cryptography.SHA256]::Create(); return ([BitConverter]::ToString($h.ComputeHash($b)) -replace '-', '') }
function Copy-Programa($de, $para) {
  [void][IO.Directory]::CreateDirectory($para)
  foreach ($n in @($Trocaveis) + 'versao.json') { [IO.File]::Copy((Join-Path $de $n), (Join-Path $para $n), $true) }
}
function Update-Programa {
  $l = $script:verLocal
  if (-not $l -or "$($l.origem)" -notmatch '^(https://raw\.githubusercontent\.com/|http://localhost:)') { return @{ ok = $false; msg = 'Este Tandan nao sabe onde buscar versao nova.' } }
  $w = $null
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $w = New-Object Net.WebClient; $w.Headers['User-Agent'] = 'Tandan'
    $bv = $w.DownloadData("$($l.origem)versao.json?$([DateTime]::UtcNow.Ticks)")
    $n = [Text.Encoding]::UTF8.GetString($bv) | ConvertFrom-Json
    if ("$($n.versao)" -notmatch '^\d+\.\d+\.\d+$' -or [version]$n.versao -le [version]$l.versao) { return @{ ok = $false; msg = 'Voce ja esta na versao mais nova.' } }
    $nova = Join-Path $pasta 'nova'; [void][IO.Directory]::CreateDirectory($nova)
    # Baixa e confere TUDO antes de trocar o primeiro.
    foreach ($a in $Trocaveis) {
      $b = $w.DownloadData("$($l.origem)$a`?$($n.versao)")
      if ((Get-Soma $b) -ne "$($n.somas.$a)") { return @{ ok = $false; msg = 'A versao nova veio incompleta. Nada mudou. Tente de novo daqui a pouco.' } }
      [IO.File]::WriteAllBytes((Join-Path $nova $a), $b)
    }
    $er = $null; [void][Management.Automation.Language.Parser]::ParseFile((Join-Path $nova 'ponte.ps1'), [ref]$null, [ref]$er)
    if ($er) { return @{ ok = $false; msg = 'A versao nova veio com defeito. Nada mudou.' } }
    # O endereco continua sendo o deste PC, venha o que vier no arquivo.
    $v = ConvertTo-Json ([ordered]@{ versao = "$($n.versao)"; origem = "$($l.origem)" })
    [IO.File]::WriteAllText((Join-Path $nova 'versao.json'), $v, [Text.Encoding]::ASCII)
  } catch { Write-Host "Atualizacao: $($_.Exception.Message)"; return @{ ok = $false; msg = 'Nao consegui baixar a versao nova. Veja se a internet esta funcionando.' } } finally { if ($w) { $w.Dispose() } }
  $ant = Join-Path $pasta 'anterior'
  try { Copy-Programa $pasta $ant } catch { return @{ ok = $false; msg = 'Nao consegui guardar a versao de agora. Nada mudou.' } }
  try { Copy-Programa $nova $pasta } catch { try { Copy-Programa $ant $pasta } catch {}; return @{ ok = $false; msg = 'Nao consegui trocar a versao. Fiquei com a de antes.' } }
  return @{ ok = $true; msg = 'Pronto.' }
}
# O programa foi trocado no disco: so reabre a ponte se os arquivos estao inteiros.
function Test-Programa {
  $v = Read-VersaoApp $pasta
  if (-not $v -or -not $v.somas) { return @{ ok = $false; msg = 'A versao nova veio incompleta. Nada mudou.' } }
  foreach ($a in $Trocaveis) { if ((Get-Soma ([IO.File]::ReadAllBytes((Join-Path $pasta $a)))) -ne "$($v.somas.$a)") { return @{ ok = $false; msg = 'A versao nova veio incompleta. Nada mudou.' } } }
  return @{ ok = $true; msg = 'Pronto.' }
}
function Restore-Programa {
  $ant = Join-Path $pasta 'anterior'; $tmp = Join-Path $pasta 'nova'
  if (-not (Read-VersaoApp $ant)) { return @{ ok = $false; msg = 'Nao tem versao anterior guardada.' } }
  try { Copy-Programa $pasta $tmp; Copy-Programa $ant $pasta; Copy-Programa $tmp $ant; return @{ ok = $true; msg = 'Pronto.' } } catch { return @{ ok = $false; msg = 'Nao consegui voltar a versao.' } }
}
$base = "http://localhost:$PortaWeb"
$fim = 0
$srv = New-Object Net.HttpListener
$srv.Prefixes.Add("$base/")
try { $srv.Start() } catch {
  Write-Host "Nao consegui abrir $base. O Tandan ja esta aberto em outra janela?"
  if (-not $SemNavegador) { Start-Process $base }
  exit 1
}
Write-Host "Tandan aberto em $base (MA2 na porta $PortaMA)."
Write-Host 'Deixe esta janela aberta. Para sair, feche-a.'
if (-not $SemNavegador) { Start-Process $base }

try {
  while ($srv.IsListening) {
    $ctx = $srv.GetContext(); $dsc = $null
    try {
      $q = $ctx.Request
      $cam = $q.Url.AbsolutePath
      # So esta tela pode falar com a ponte: barra outros sites abertos no navegador.
      $origem = $q.Headers['Origin']
      if ($q.Headers['Host'] -ne "localhost:$PortaWeb" -or ($origem -and $origem -ne $base)) { Send-Json $ctx 403 @{ ok = $false; msg = 'Origem recusada.' }; continue }
      if ($q.HttpMethod -eq 'GET' -and ($cam -eq '/' -or $cam -eq '/index.html')) {
        Send-Resposta $ctx 200 'text/html; charset=utf-8' ([IO.File]::ReadAllBytes((Join-Path $pasta 'index.html'))); continue
      }
      if ($q.HttpMethod -eq 'GET' -and $cam -eq '/estado') {
        $dsc = Read-VersaoApp $pasta
        Send-Json $ctx 200 @{ ok = $true; logado = $script:logado; porta = $PortaMA; simulador = ($PortaMA -ne 30000); bloco = $true; plugin = [bool]$usaPlugin; versao = (Get-Versao); guardado = (Test-Path -LiteralPath $arqEntrada); versaoApp = "$($script:verLocal.versao)"; anterior = "$((Read-VersaoApp (Join-Path $pasta 'anterior')).versao)"; aplicativo = [bool]$Aplicativo; noDisco = "$($dsc.versao)"; notasDisco = "$($dsc.notas)" }; continue
      }
      if ($q.HttpMethod -eq 'GET' -and $cam -eq '/dados') {
        $arq = Join-Path $PastaDados 'dados.json'
        if (Test-Path $arq) { $ctx.Response.Headers['X-Versao'] = Get-Versao; Send-Resposta $ctx 200 'application/json; charset=utf-8' ([IO.File]::ReadAllBytes($arq)) } else { Send-Json $ctx 404 @{ ok = $false } }
        continue
      }
      if ($q.HttpMethod -eq 'GET' -and $cam -eq '/versao') { Send-Json $ctx 200 @{ ok = $true; versao = "$($script:verLocal.versao)"; origem = "$($script:verLocal.origem)" }; continue }
      if ($q.HttpMethod -eq 'GET' -and $cam -eq '/salvos') {
        $l = @(); if (Test-Path -LiteralPath $PastaSalvos) { $l = @(Get-ChildItem -LiteralPath $PastaSalvos -Filter '*.json' -File | Sort-Object LastWriteTime -Descending | Where-Object { Get-NomeOk $_.Name 'json' } | Select-Object -First 500 | ForEach-Object { "$($_.Name)" }) }
        Send-Json $ctx 200 @{ ok = $true; itens = $l }; continue
      }
      if ($q.HttpMethod -eq 'GET' -and $cam -eq '/salvo') {
        $nm = $q.QueryString['nome']; $arq = Join-Path $PastaSalvos 'x'
        if (Get-NomeOk $nm 'json') { $arq = Join-Path $PastaSalvos $nm }
        if (Test-Path -LiteralPath $arq) { Send-Resposta $ctx 200 'application/json; charset=utf-8' ([IO.File]::ReadAllBytes($arq)) } else { Send-Json $ctx 200 @{ ok = $false; msg = 'Nao achei esse arquivo.' } }
        continue
      }
      if ($q.HttpMethod -ne 'POST') { Send-Json $ctx 404 @{ ok = $false; msg = 'Nao existe.' }; continue }
      if ($q.Headers['X-Luz-Facil'] -ne '1') { Send-Json $ctx 403 @{ ok = $false; msg = 'Pedido recusado.' }; continue }
      if ($cam -eq '/video') {
        $nm = $q.QueryString['nome']
        if (-not (Get-NomeOk $nm 'mp4')) { Send-Json $ctx 400 @{ ok = $false; msg = 'Nome de video invalido.' }; continue }
        $tmp = $null
        try {
          $arq = Get-Livre $PastaVideos $nm; $tmp = "$arq.parte"
          $fs = [IO.File]::Create($tmp); try { $q.InputStream.CopyTo($fs, 1048576) } finally { $fs.Close() }
          [IO.File]::Move($tmp, $arq)
          Send-Json $ctx 200 @{ ok = $true; nome = [IO.Path]::GetFileName($arq) }
        } catch {
          Write-Host "Erro no video: $($_.Exception.Message)"
          if ($tmp -and (Test-Path -LiteralPath $tmp)) { [IO.File]::Delete($tmp) }
          Send-Json $ctx 200 @{ ok = $false; msg = 'Nao consegui salvar o video. Veja se tem espaco no computador.' }
        }
        continue
      }
      $rd = New-Object IO.StreamReader($q.InputStream, [Text.Encoding]::UTF8)
      $corpo = $rd.ReadToEnd()
      $d = $corpo | ConvertFrom-Json
      if ($cam -eq '/dados') {
        if (-not $d.musicas -or -not $d.cores) { Send-Json $ctx 400 @{ ok = $false }; continue }
        $v = $q.Headers['X-Versao']
        if ($v -and $v -ne (Get-Versao)) { Send-Json $ctx 200 @{ ok = $false; conflito = $true }; continue }
        # Uma copia automatica por dia, de como estava antes da primeira mudanca.
        try {
          $velho = Join-Path $PastaDados 'dados.json'; $dia = Join-Path $PastaSalvos ('Automatica ' + (Get-Date).ToString('yyyy-MM-dd') + '.json')
          if ((Test-Path -LiteralPath $velho) -and -not (Test-Path -LiteralPath $dia)) {
            [void][IO.Directory]::CreateDirectory($PastaSalvos)
            [IO.File]::WriteAllText($dia, '{"tipo":"tudo","dados":' + [IO.File]::ReadAllText($velho, [Text.Encoding]::UTF8) + '}', (New-Object Text.UTF8Encoding $false))
          }
        } catch { Write-Host "Copia do dia: $($_.Exception.Message)" }
        # Grava num arquivo novo e so depois troca, para nunca ficar pela metade.
        $arq = Join-Path $PastaDados 'dados.json'
        [IO.File]::WriteAllText("$arq.novo", $corpo, (New-Object Text.UTF8Encoding $false))
        if (Test-Path $arq) { [IO.File]::Replace("$arq.novo", $arq, "$arq.anterior") } else { [IO.File]::Move("$arq.novo", $arq) }
        Send-Json $ctx 200 @{ ok = $true; versao = (Get-Versao) }; continue
      }
      if ($cam -eq '/salvar') {
        $nm = $q.QueryString['nome']
        if (-not (Get-NomeOk $nm 'json') -or $d.tipo -notin 'musica', 'tudo') { Send-Json $ctx 400 @{ ok = $false; msg = 'Copia invalida.' }; continue }
        try { $arq = Get-Livre $PastaSalvos $nm; [IO.File]::WriteAllText($arq, $corpo, (New-Object Text.UTF8Encoding $false)); Send-Json $ctx 200 @{ ok = $true; nome = [IO.Path]::GetFileName($arq) } }
        catch { Send-Json $ctx 200 @{ ok = $false; msg = 'Nao consegui salvar a copia na pasta Documentos.' } }
        continue
      }
      if ($cam -eq '/pasta') {
        $p = $PastaSalvos; if ($d.qual -eq 'videos') { $p = $PastaVideos }
        [void][IO.Directory]::CreateDirectory($p); Start-Process explorer.exe -ArgumentList "`"$p`""
        Send-Json $ctx 200 @{ ok = $true }; continue
      }
      if ($cam -eq '/atualizar' -or $cam -eq '/voltar' -or $cam -eq '/recarregar') {
        if (-not $Aplicativo) { Send-Json $ctx 200 @{ ok = $false; msg = 'Abra pelo aplicativo Tandan para trocar de versao.' }; continue }
        if ($cam -eq '/voltar') { $r = Restore-Programa } elseif ($cam -eq '/recarregar') { $r = Test-Programa } else { $r = Update-Programa }
        Send-Json $ctx 200 $r
        # 42 avisa o aplicativo para abrir a ponte de novo, ja na outra versao.
        if ($r.ok) { $fim = 42; break }
        continue
      }
      if ($cam -eq '/esquecer') {
        try { if (Test-Path -LiteralPath $arqEntrada) { [IO.File]::Delete($arqEntrada) }; Send-Json $ctx 200 @{ ok = $true } } catch { Send-Json $ctx 200 @{ ok = $false; msg = 'Nao consegui apagar a senha guardada.' } }
        continue
      }
      if ($cam -eq '/conectar') {
        if ($d.guardado -eq $true) {
          $g = Read-Entrada
          if ($g) { $r = Connect-MA $g.u $g.s } else { $r = @{ ok = $false; msg = 'Nao achei senha guardada neste PC. Digite de novo.' } }
          $g = $null
        } else {
          $r = Connect-MA $d.usuario $d.senha
          if ($r.ok -and $d.lembrar -eq $true) { try { Save-Entrada $d.usuario $d.senha } catch { Write-Host 'Nao consegui guardar a senha.' } }
        }
        Send-Json $ctx 200 $r
      }
      elseif ($cam -eq '/sair') { Close-MA; Send-Json $ctx 200 @{ ok = $true; msg = 'Desconectado.' } }
      elseif ($cam -eq '/enviar' -and $d.mesa -eq $true) { Send-Json $ctx 200 (Invoke-Mesa $d.comandos) }
      elseif ($cam -eq '/enviar') { Send-Json $ctx 200 (Invoke-Lote $d.comandos ($d.gravar -eq $true) ($d.bloco -eq $true)) }
      else { Send-Json $ctx 404 @{ ok = $false; msg = 'Nao existe.' } }
    } catch {
      Write-Host "Erro: $($_.Exception.Message)"
      try { Send-Json $ctx 500 @{ ok = $false; msg = 'Erro na ponte.' } } catch {}
    }
  }
} finally { Close-MA; $srv.Stop() }
exit $fim
