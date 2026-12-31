# Monta o Tandan.exe e o instalador com o compilador que ja vem no Windows. MANTENHA EM ASCII.
# Uso: montar.ps1 -Versao 1.0.0 -Origem https://raw.githubusercontent.com/DONO/tandan/main/app/ [-Notas "..."]
param([string]$Versao = '1.0.0', [string]$Origem = '', [string]$Notas = '', [string]$Saida = '')
$ErrorActionPreference = 'Stop'
$fonte = Split-Path -Parent $MyInvocation.MyCommand.Path; $raiz = Split-Path -Parent $fonte; $app = Join-Path $raiz 'app'
if (-not $Saida) { $Saida = Join-Path $raiz 'pronto' }
[void][IO.Directory]::CreateDirectory($Saida)
Add-Type -AssemblyName System.Drawing

# Icone: o T de luz, em varios tamanhos.
$ico = Join-Path $fonte 'tandan.ico'; $png = @()
foreach ($t in 16, 24, 32, 48, 64, 256) {
  $b = New-Object Drawing.Bitmap $t, $t; $g = [Drawing.Graphics]::FromImage($b); $g.SmoothingMode = 'AntiAlias'; $k = $t / 32.0
  $c = New-Object Drawing.Drawing2D.GraphicsPath; $r = 14 * $k; $f = $t - $r
  $c.AddArc(0, 0, $r, $r, 180, 90); $c.AddArc($f, 0, $r, $r, 270, 90); $c.AddArc($f, $f, $r, $r, 0, 90); $c.AddArc(0, $f, $r, $r, 90, 90); $c.CloseFigure()
  $g.FillPath((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(27, 24, 25))), $c)
  $g.FillRectangle((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(246, 241, 236))), [single](6 * $k), [single](6 * $k), [single](20 * $k), [single](5 * $k))
  $pt = [Drawing.PointF[]]@((New-Object Drawing.PointF (14 * $k), (13 * $k)), (New-Object Drawing.PointF (18 * $k), (13 * $k)), (New-Object Drawing.PointF (23 * $k), (26 * $k)), (New-Object Drawing.PointF (9 * $k), (26 * $k)))
  $g.FillPolygon((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(243, 201, 105))), $pt)
  $m = New-Object IO.MemoryStream; $b.Save($m, [Drawing.Imaging.ImageFormat]::Png); $png += , @($t, $m.ToArray()); $g.Dispose(); $b.Dispose()
}
$w = New-Object IO.BinaryWriter ([IO.File]::Create($ico))
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$png.Count); $pos = 6 + 16 * $png.Count
foreach ($p in $png) { $s = $p[0] % 256; $w.Write([byte]$s); $w.Write([byte]$s); $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$p[1].Length); $w.Write([uint32]$pos); $pos += $p[1].Length }
foreach ($p in $png) { $w.Write([byte[]]$p[1]) }
$w.Close()

# versao.json: diz a versao, de onde baixar a proxima e a soma de cada arquivo.
$somas = [ordered]@{}
foreach ($n in 'index.html', 'ponte.ps1', 'simulador.ps1') { $somas[$n] = (Get-FileHash (Join-Path $app $n) -Algorithm SHA256).Hash }
$j = ConvertTo-Json ([ordered]@{ versao = $Versao; origem = $Origem; notas = $Notas; somas = $somas })
[IO.File]::WriteAllText((Join-Path $app 'versao.json'), $j, (New-Object Text.UTF8Encoding $false))

$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$exe = Join-Path $Saida 'Tandan.exe'
& $csc /nologo /codepage:65001 /target:winexe /optimize+ "/win32icon:$ico" "/out:$exe" /r:System.Windows.Forms.dll /r:System.Drawing.dll (Join-Path $fonte 'Tandan.cs')
if ($LASTEXITCODE) { throw 'Tandan.cs' }
$res = @("/resource:$exe,Tandan.exe", "/resource:$ico,tandan.ico", "/resource:$(Join-Path $fonte 'LEIA-ME.txt'),LEIA-ME.txt")
foreach ($n in 'index.html', 'ponte.ps1', 'simulador.ps1', 'versao.json') { $res += "/resource:$(Join-Path $app $n),$n" }
& $csc /nologo /codepage:65001 /target:winexe /optimize+ "/win32icon:$ico" "/out:$(Join-Path $Saida 'Instalar Tandan.exe')" /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:Microsoft.CSharp.dll /r:System.Core.dll $res (Join-Path $fonte 'Instalar.cs')
if ($LASTEXITCODE) { throw 'Instalar.cs' }
Get-ChildItem $Saida | ForEach-Object { "$($_.Name) $($_.Length)" }
