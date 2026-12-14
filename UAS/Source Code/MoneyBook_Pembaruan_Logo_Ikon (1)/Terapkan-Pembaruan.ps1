[CmdletBinding()]
param(
    [string]$ProjectPath = (Join-Path (Split-Path $PSScriptRoot -Parent) 'MoneyBook')
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$project = (Resolve-Path -LiteralPath $ProjectPath).Path
$encoding = New-Object System.Text.UTF8Encoding($false)
$plan = [ordered]@{}

function Read-ProjectText([string]$RelativePath) {
    $path = Join-Path $project $RelativePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "File proyek tidak ditemukan: $RelativePath"
    }
    return [IO.File]::ReadAllText($path)
}

function Plan-Text([string]$RelativePath, [string]$Text) {
    $plan[$RelativePath] = $encoding.GetBytes($Text)
}

function Get-ClassEnd([string]$Text, [int]$Start) {
    $depth = 0
    for ($index = $Start; $index -lt $Text.Length; $index++) {
        if ($Text[$index] -eq '{') { $depth++ }
        if ($Text[$index] -eq '}') {
            $depth--
            if ($depth -eq 0) { return $index + 1 }
        }
    }
    throw 'Struktur MoneyIconTile belum dapat dikenali.'
}

$pubspec = Read-ProjectText 'pubspec.yaml'
if ($pubspec -notmatch '(?m)^name:\s*moneybook_personal\s*$') {
    throw 'Pilih folder MoneyBook yang berisi pubspec.yaml aplikasi ini.'
}

$app = Read-ProjectText 'lib/app.dart'
if ($app -notmatch '_privateAmount\s*\(' -or $app -notmatch '_hideBalance') {
    throw 'Fungsi privasi saldo belum dikenali. Kirim lib/app.dart untuk penyesuaian.'
}

$metricPattern = '(?s)\bWidget\s+_balanceMetric\s*\(.*?(?=\r?\n {2}(?:Future<|List<|Widget\b|void\b|bool\b|int\b|String\b|@override))'
$metrics = [regex]::Matches($app, $metricPattern)
if ($metrics.Count -ne 1) {
    throw 'Panel saldo belum dapat dikenali. Kirim lib/app.dart untuk penyesuaian.'
}
$metric = $metrics[0]
$patchedMetric = [regex]::Replace($metric.Value, '(?<![\w])money\(\s*amount\s*\)', '_privateAmount(amount)')
if ($patchedMetric -notmatch '_privateAmount\(\s*amount\s*\)') {
    throw 'Nominal pemasukan dan pengeluaran dalam panel belum dapat dikenali.'
}
$app = $app.Substring(0, $metric.Index) + $patchedMetric + $app.Substring($metric.Index + $metric.Length)

$icons = [ordered]@{
    'south_west_rounded' = 'move_to_inbox_rounded'
    'call_received_rounded' = 'move_to_inbox_rounded'
    'north_east_rounded' = 'outbox_rounded'
    'call_made_rounded' = 'outbox_rounded'
    'document_scanner_outlined' = 'document_scanner_rounded'
    'qr_code_scanner_rounded' = 'document_scanner_rounded'
    'track_changes_rounded' = 'pie_chart_rounded'
    'donut_small_rounded' = 'pie_chart_rounded'
    'receipt_long_outlined' = 'receipt_long_rounded'
    'savings_outlined' = 'savings_rounded'
    'account_balance_outlined' = 'account_balance_rounded'
    'payments_outlined' = 'payments_rounded'
    'phone_android_outlined' = 'smartphone_rounded'
    'phone_android_rounded' = 'smartphone_rounded'
    'wallet_outlined' = 'wallet_rounded'
    'home_outlined' = 'home_rounded'
    'bar_chart_outlined' = 'bar_chart_rounded'
    'pie_chart_outline' = 'pie_chart_rounded'
    'camera_alt_outlined' = 'camera_alt_rounded'
    'photo_library_outlined' = 'photo_library_rounded'
    'settings_outlined' = 'settings_rounded'
    'email_outlined' = 'mail_rounded'
    'lock_outline' = 'lock_rounded'
    'password_outlined' = 'password_rounded'
    'switch_account_outlined' = 'switch_account_rounded'
    'notifications_none' = 'notifications_rounded'
    'calendar_today_outlined' = 'calendar_month_rounded'
    'copy_outlined' = 'content_copy_rounded'
    'copy_all_outlined' = 'copy_all_rounded'
    'delete_outline' = 'delete_outline_rounded'
    'image_outlined' = 'image_rounded'
    'add_card_outlined' = 'add_card_rounded'
    'event_outlined' = 'event_rounded'
    'flag_outlined' = 'flag_rounded'
    'smartphone_outlined' = 'smartphone_rounded'
    'person_outline' = 'person_rounded'
    'person_outlined' = 'person_rounded'
    'two_wheeler_outlined' = 'two_wheeler_rounded'
    'health_and_safety_outlined' = 'health_and_safety_rounded'
    'school_outlined' = 'school_rounded'
    'flight_takeoff_outlined' = 'flight_takeoff_rounded'
    'house_outlined' = 'house_rounded'
    'devices_outlined' = 'devices_rounded'
}

function Update-Icons([string]$Text) {
    foreach ($icon in $icons.Keys) {
        $pattern = '\bIcons\.' + [regex]::Escape($icon) + '\b'
        $Text = [regex]::Replace($Text, $pattern, ('Icons.' + $icons[$icon]))
    }
    return $Text
}

function Update-PrivacyCopy([string]$Text) {
    return $Text.Replace('Sembunyikan total saldo di Beranda', 'Sembunyikan nominal panel saldo').Replace('Sembunyikan saldo di Beranda', 'Sembunyikan nominal panel saldo').Replace('Hide total balance on Home', 'Hide amounts in the balance panel').Replace('Sembunyikan jumlah baki pada Laman Utama', 'Sembunyikan amaun dalam panel baki').Replace('Ikon mata di Beranda menyembunyikan total saldo.', 'Ikon mata menyembunyikan semua nominal di panel saldo.').Replace('The eye icon on Home hides your total balance.', 'The eye icon hides all amounts in the balance panel.').Replace('Ikon mata pada Laman Utama menyembunyikan jumlah baki.', 'Ikon mata menyembunyikan semua amaun dalam panel baki.')
}

Plan-Text 'lib/app.dart' (Update-PrivacyCopy (Update-Icons $app))
$catalogPath = Join-Path $project 'lib/l10n/catalog.dart'
if (Test-Path -LiteralPath $catalogPath -PathType Leaf) {
    $catalog = [IO.File]::ReadAllText($catalogPath)
    $updatedCatalog = Update-PrivacyCopy $catalog
    if ($updatedCatalog -cne $catalog) {
        Plan-Text 'lib/l10n/catalog.dart' $updatedCatalog
    }
}

$palette = Read-ProjectText 'lib/presentation/palette.dart'
$classMatch = [regex]::Match($palette, 'class MoneyIconTile extends StatelessWidget\s*\{')
if (-not $classMatch.Success) {
    throw 'Komponen ikon MoneyIconTile belum dikenali. Kirim palette.dart untuk penyesuaian.'
}
$opening = $palette.IndexOf('{', $classMatch.Index)
$classEnd = Get-ClassEnd $palette $opening
$newTile = @'
class MoneyIconTile extends StatelessWidget {
  const MoneyIconTile(
    this.icon, {
    super.key,
    this.size = 40,
    this.fill = cream,
    this.color = ochre,
  });

  final IconData icon;
  final double size;
  final Color fill;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (icon == Icons.account_balance_wallet_outlined && size == 33) {
      return MoneyBrandMark(size: size);
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(color: color.withValues(alpha: .10), width: .7),
        borderRadius: BorderRadius.circular(size * .25),
      ),
      child: Icon(icon, color: color, size: size * .54),
    );
  }
}
'@
$palette = $palette.Substring(0, $classMatch.Index) + $newTile + $palette.Substring($classEnd)
$brandMatch = [regex]::Match($palette, 'class MoneyBrandMark extends StatelessWidget\s*\{')
$newBrand = @'
class MoneyBrandMark extends StatelessWidget {
  const MoneyBrandMark({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/branding/moneybook_logo.png',
    width: size,
    height: size,
    fit: BoxFit.contain,
    excludeFromSemantics: true,
  );
}
'@
if ($brandMatch.Success) {
    $brandOpening = $palette.IndexOf('{', $brandMatch.Index)
    $brandEnd = Get-ClassEnd $palette $brandOpening
    $palette = $palette.Substring(0, $brandMatch.Index) + $newBrand + $palette.Substring($brandEnd)
} else {
    $palette += "`n`n" + $newBrand
}
Plan-Text 'lib/presentation/palette.dart' $palette

$presentation = Join-Path $project 'lib/presentation'
foreach ($file in (Get-ChildItem -LiteralPath $presentation -Filter '*.dart' -File)) {
    if ($file.Name -eq 'palette.dart') { continue }
    $text = [IO.File]::ReadAllText($file.FullName)
    $updated = Update-Icons $text
    if ($file.Name -in @('login_page.dart', 'register_page.dart')) {
        $brandPattern = 'Icon\(\s*Icons\.account_balance_wallet_outlined,\s*color:\s*ochre,\s*size:\s*25,?\s*\)'
        $updated = [regex]::Replace($updated, $brandPattern, 'MoneyBrandMark(size: 52)')
        $avatarPattern = 'CircleAvatar\(\s*radius:\s*26,\s*backgroundColor:\s*cream,\s*child:\s*MoneyBrandMark\(size:\s*52\),?\s*\)'
        $updated = [regex]::Replace($updated, $avatarPattern, 'MoneyBrandMark(size: 52)')
    }
    if ($updated -cne $text) {
        Plan-Text ('lib/presentation/' + $file.Name) $updated
    }
}

if ($pubspec -notmatch '(?m)^\s*-\s*assets/(?:branding/?|branding/moneybook_logo\.png|)\s*$') {
    $assetLines = [regex]::Matches($pubspec, '(?m)^  assets:\s*(?:\r?\n|$)')
    if ($assetLines.Count -gt 1) { throw 'Lebih dari satu bagian assets ditemukan di pubspec.yaml.' }
    if ($assetLines.Count -eq 1) {
        $line = $assetLines[0]
        $pubspec = $pubspec.Insert($line.Index + $line.Length, "    - assets/branding/moneybook_logo.png`n")
    } else {
        $flutterLine = [regex]::Match($pubspec, '(?m)^flutter:\s*(?:\r?\n|$)')
        if (-not $flutterLine.Success) { throw 'Bagian flutter di pubspec.yaml belum dikenali.' }
        $pubspec = $pubspec.Insert($flutterLine.Index + $flutterLine.Length, "  assets:`n    - assets/branding/moneybook_logo.png`n")
    }
    Plan-Text 'pubspec.yaml' $pubspec
}

$manifestPath = 'android/app/src/main/AndroidManifest.xml'
$manifest = Read-ProjectText $manifestPath
if ($manifest -notmatch 'android:icon="[^"]+"') { throw 'Ikon aplikasi pada manifest belum dikenali.' }
$manifest = [regex]::Replace($manifest, 'android:icon="[^"]+"', 'android:icon="@mipmap/ic_launcher_moneybook"')
if ($manifest -match 'android:roundIcon="[^"]+"') {
    $manifest = [regex]::Replace($manifest, 'android:roundIcon="[^"]+"', 'android:roundIcon="@mipmap/ic_launcher_moneybook"')
}
Plan-Text $manifestPath $manifest

$assetRoot = Join-Path $PSScriptRoot 'files'
foreach ($asset in (Get-ChildItem -LiteralPath $assetRoot -Recurse -File)) {
    $relative = $asset.FullName.Substring($assetRoot.Length).TrimStart([char[]]@('/', '\'))
    if ($relative.StartsWith('web') -and -not (Test-Path -LiteralPath (Join-Path $project 'web'))) { continue }
    $plan[$relative] = [IO.File]::ReadAllBytes($asset.FullName)
}

# Each launcher density uses a unique name, so older adaptive resources cannot override it.
$launchers = @($plan.Keys | Where-Object { $_ -match '[/\\]ic_launcher\.png$' })
foreach ($relative in $launchers) {
    $renamed = $relative -replace 'ic_launcher\.png$', 'ic_launcher_moneybook.png'
    $plan[$renamed] = $plan[$relative]
    $plan.Remove($relative)
}

foreach ($relative in $plan.Keys) {
    $target = Join-Path $project $relative
    if ((Test-Path -LiteralPath $target) -and -not (Test-Path -LiteralPath $target -PathType Leaf)) {
        throw "Lokasi tujuan bukan file: $relative"
    }
}

$backupRoot = Join-Path (Split-Path $project -Parent) 'MoneyBook_Backups'
$backup = Join-Path $backupRoot ('moneybook-backup-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
$originals = @{}
New-Item -ItemType Directory -Path $backup | Out-Null
foreach ($relative in $plan.Keys) {
    $target = Join-Path $project $relative
    $exists = Test-Path -LiteralPath $target -PathType Leaf
    $originals[$relative] = $exists
    if ($exists) {
        $saved = Join-Path $backup $relative
        [IO.Directory]::CreateDirectory((Split-Path $saved -Parent)) | Out-Null
        [IO.File]::Copy($target, $saved)
    }
}
[IO.File]::WriteAllText((Join-Path $backup 'files.json'), (ConvertTo-Json -InputObject $originals), $encoding)

$written = New-Object 'System.Collections.Generic.List[string]'
try {
    foreach ($relative in $plan.Keys) {
        $target = Join-Path $project $relative
        [IO.Directory]::CreateDirectory((Split-Path $target -Parent)) | Out-Null
        $written.Add($relative)
        [IO.File]::WriteAllBytes($target, [byte[]]$plan[$relative])
    }
} catch {
    foreach ($relative in $written) {
        $target = Join-Path $project $relative
        if ($originals[$relative]) {
            [IO.File]::Copy((Join-Path $backup $relative), $target, $true)
        } elseif (Test-Path -LiteralPath $target) {
            [IO.File]::Delete($target)
        }
    }
    throw
}

Write-Host 'Pembaruan saldo, ikon, dan logo sudah diterapkan.' -ForegroundColor Green
Write-Host "Cadangan file sebelum pembaruan: $backup"
Write-Host 'Jalankan flutter pub get lalu flutter run di folder MoneyBook.'
