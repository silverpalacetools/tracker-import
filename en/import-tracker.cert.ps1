# SPDX-License-Identifier: AGPL-3.0-only
#
# Silver Palace Tools - import your Silver Palace gacha history (Revelation Records) into the Silver Palace
# Tools Gacha Tracker.
# Copyright (C) 2026 Silver Palace Tools - https://silverpalacetools.com
#
# This program is free software: you can redistribute it and/or modify it under the terms of the GNU Affero
# General Public License version 3 as published by the Free Software Foundation.
#
# This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the
# implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU Affero General Public
# License for more details. You should have received a copy of the GNU Affero General Public License along with
# this program. If not, see <https://www.gnu.org/licenses/agpl-3.0.html>.
#
# Attribution (under Section 7(b) of the AGPL-3.0): when copying, modifying or redistributing this script, in
# whole or in part, you must keep this copyright notice intact and credit the source: "Silver Palace Tools -
# https://silverpalacetools.com". Modified versions must be clearly marked as modified, and their source code
# must be released under the same AGPL-3.0 licence, including when they are only offered to users over a
# network.
#
# How to use: on the Silver Palace Tools Gacha Tracker page, copy the command shown there, paste it into Windows
# PowerShell and run it. The command for this language:
#   iwr -UseBasicParsing -Headers @{"User-Agent"="Mozilla/5.0"} https://raw.githubusercontent.com/silverpalacetools/tracker-import/main/en/import-tracker.cert.ps1 | iex
# The script opens a temporary proxy on your PC that applies only to the game's gacha history page, and installs
# a temporary certificate to read the key of each banner when you open Revelation Records. It then prints the
# import string and copies it to the clipboard; you paste the string into the box on the Gacha Tracker page to
# import.
# With this command the script does not send your data anywhere by itself: it only calls the game's gacha
# history server to check the keys it captured.
# When it finishes, even after an error or if you press Ctrl+C, the script restores your previous proxy settings
# and removes the temporary certificate.
#
# Options: run it with parameters using the command below.
#   & ([scriptblock]::Create((iwr -UseBasicParsing https://raw.githubusercontent.com/silverpalacetools/tracker-import/main/en/import-tracker.cert.ps1).Content)) -TimeoutSec 300 -NoVerify
# -TimeoutSec N: stop waiting after N seconds instead of waiting for Enter.
# -NoVerify: do not check keys with the game server (faster, but a broken key is only found when importing).
#
# Gacha Tracker page: https://silverpalacetools.com/tracker
param(
    [int]$TimeoutSec = 0,
    [switch]$NoVerify,
    [switch]$NoRootInstall
)

$script:Text = @{
    Title            = "Silver Palace Tools - Import Silver Palace gacha history"
    StepPrepare      = "Step 1/3: Prepare the temporary certificate and local proxy"
    StepGame         = "Step 2/3: Open the gacha history in game"
    StepPaste        = "Step 3/3: Paste the string into the Gacha Tracker page"
    ProxyWarn        = "This PC has proxy {0} enabled (Requestly, VPN...). Turn it off first to avoid conflicts."
    CertOldFail      = "Could not remove old certificate {0}: {1}"
    CertPrompt       = "Windows will ask whether to install the certificate `"SilverPalace Tracker Temp CA`": press Yes."
    CertNote         = "The certificate is only used for the gacha history page, its private key is deleted right away, and it is removed when the script ends."
    CertDone         = "Temporary certificate installed."
    ProxyReady       = "Local proxy 127.0.0.1:{0} is on, applied only to the gacha history page."
    GameIntro        = "Go into the game and do this in order:"
    Step1            = "1) Open Revelation Records (gacha history)."
    Step2            = "2) Click EACH banner in turn (all 5), waiting for each page to load."
    Step3            = "3) Come back to this window and press Enter."
    AutoStop         = "(The script stops waiting after {0} seconds.)"
    Waiting          = "Waiting for the gacha history page..."
    NoRequest        = "No request from the gacha history page yet. If the page was open before you ran the script, close it and open it again."
    TlsError         = "The history page rejected the temporary certificate. Make sure you pressed Yes when Windows asked, then close and reopen the history page."
    PoolOk           = "Captured the key of banner {0} (UID {1}): {2}"
    NoRecords        = "no records yet"
    Pages            = "{0}, {1} pages"
    NotVerified      = "not verified"
    TokenBad         = "Key {0} is not usable (it may have expired). Click that banner again in game."
    UnexpectedError  = "Unexpected error: {0}"
    Support          = "Please take a screenshot of this window and send it to Silver Palace Tools for help."
    Cleanup          = "Cleaning up: restoring proxy settings, removing the temporary certificate..."
    CertRemovePrompt = "Windows may ask to delete the certificate `"SilverPalace Tracker Temp CA`": press Yes."
    CleanupDone      = "Proxy settings restored and temporary certificate removed."
    NoToken          = "No banner key was captured."
    NoTokenHint      = "Check that you pressed Yes when Windows asked to install the certificate, opened Revelation Records AFTER the script reached Step 2/3, and turned off any other VPN/proxy."
    RunAgain         = "Then run the command from the Gacha Tracker page again."
    Account          = "Account: UID {0}, server {1}"
    SkipUnknownPool  = "skipped: unknown banner"
    SkipOtherAccount = "skipped: different UID/server"
    Copied           = "Copied the import string ({0} banners) to the clipboard."
    PasteHint        = "Go back to the Gacha Tracker page, paste (Ctrl+V) into the import box and click Import."
    CopyFailed       = "Could not copy automatically. Select the whole string below, copy it (Ctrl+C) and paste it into the import box on the Gacha Tracker page."
    KeepPrivate      = "This string contains keys that read your gacha history: do not share it. The keys only work for a limited time."
    MissingBanners   = "The game has 5 banners and only {0} were captured. To get them all, run again and click every banner."
    PressEnter       = "Press Enter to close this window"
}

# Moi vung server co host lich su gacha rieng, cung mot mau: pd-release-<vung>-gacha.silverpalacegame.com
# (da thay that: asia, hmt). Chi chan cac host khop mau nay; host khac di thang.
$script:GachaHostPattern = '^pd-release-[a-z0-9]+-gacha\.silverpalacegame\.com$'
$script:GachaPacPattern = 'pd-release-*-gacha.silverpalacegame.com'
$script:GachaCertName = '*.silverpalacegame.com'
$script:ListPath = '/server/index.php/gacha/get_list'
$script:CertName = 'SilverPalace Tracker Temp'
$script:InetKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'

$script:Meta = @{}
$script:Pools = [ordered]@{}
$script:PendingPool = $null
$script:SeenTokens = @{}
$script:UnknownCount = 0
$script:RequestCount = 0
$script:ShownTlsError = $false

$proxySource = @'
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Security;
using System.Net.Sockets;
using System.Security.Authentication;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;

public class SpGachaProxy
{
    public readonly ConcurrentQueue<string> Events = new ConcurrentQueue<string>();
    public int Port;
    private readonly Regex hostPattern;
    private readonly string pacPattern;
    private readonly X509Certificate2 cert;
    private TcpListener listener;
    private volatile bool running;

    public SpGachaProxy(string hostPattern, string pacPattern, X509Certificate2 cert)
    {
        this.hostPattern = new Regex(hostPattern, RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        this.pacPattern = pacPattern;
        this.cert = cert;
    }

    public void Start()
    {
        listener = new TcpListener(IPAddress.Loopback, 0);
        listener.Start();
        Port = ((IPEndPoint)listener.LocalEndpoint).Port;
        running = true;
        Task.Run((Func<Task>)AcceptLoop);
    }

    public void Stop()
    {
        running = false;
        try { listener.Stop(); } catch { }
    }

    public string PacScript()
    {
        return "function FindProxyForURL(url, host) {\n" +
               "  if (shExpMatch(host, \"" + pacPattern + "\")) return \"PROXY 127.0.0.1:" + Port + "\";\n" +
               "  return \"DIRECT\";\n}\n";
    }

    private async Task AcceptLoop()
    {
        while (running)
        {
            TcpClient client;
            try { client = await listener.AcceptTcpClientAsync(); }
            catch { if (!running) return; continue; }
            TcpClient c = client;
            Task ignored = Task.Run(() => Handle(c));
        }
    }

    private async Task Handle(TcpClient client)
    {
        using (client)
        {
            try
            {
                client.NoDelay = true;
                NetworkStream ns = client.GetStream();
                string head = await ReadHead(ns);
                if (head == null) return;
                string first = head.Substring(0, head.IndexOf("\r\n"));
                string[] parts = first.Split(' ');
                if (parts.Length < 2) return;

                if (parts[0] == "GET" && parts[1].StartsWith("/sp.pac"))
                {
                    byte[] body = Encoding.ASCII.GetBytes(PacScript());
                    await WriteAscii(ns, "HTTP/1.1 200 OK\r\nContent-Type: application/x-ns-proxy-autoconfig\r\n" +
                        "Cache-Control: no-store\r\nContent-Length: " + body.Length + "\r\nConnection: close\r\n\r\n");
                    await ns.WriteAsync(body, 0, body.Length);
                    return;
                }

                if (parts[0] == "CONNECT")
                {
                    string target = parts[1];
                    string h = target;
                    int port = 443;
                    int i = target.LastIndexOf(':');
                    if (i > 0) { h = target.Substring(0, i); port = int.Parse(target.Substring(i + 1)); }
                    await WriteAscii(ns, "HTTP/1.1 200 Connection Established\r\n\r\n");
                    if (hostPattern.IsMatch(h)) await Mitm(ns, h, port);
                    else await Tunnel(ns, h, port);
                    return;
                }

                await WriteAscii(ns, "HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
            }
            catch (Exception e)
            {
                Events.Enqueue("E\t" + e.GetBaseException().Message);
            }
        }
    }

    private async Task Mitm(NetworkStream clientNs, string h, int port)
    {
        using (SslStream down = new SslStream(clientNs, false))
        {
            try
            {
                await down.AuthenticateAsServerAsync(cert, false, SslProtocols.None, false);
            }
            catch (Exception e)
            {
                Events.Enqueue("X\t" + e.GetBaseException().Message);
                return;
            }
            using (TcpClient up = new TcpClient())
            {
                await up.ConnectAsync(h, port);
                up.NoDelay = true;
                using (SslStream upSsl = new SslStream(up.GetStream(), false))
                {
                    await upSsl.AuthenticateAsClientAsync(h, null, SslProtocols.None, true);
                    RequestParser parser = new RequestParser(this, h.ToLowerInvariant());
                    Task a = Pump(down, upSsl, parser);
                    Task b = Pump(upSsl, down, null);
                    await Task.WhenAny(a, b);
                }
            }
        }
    }

    private async Task Tunnel(NetworkStream clientNs, string h, int port)
    {
        using (TcpClient up = new TcpClient())
        {
            await up.ConnectAsync(h, port);
            NetworkStream us = up.GetStream();
            await Task.WhenAny(Pump(clientNs, us, null), Pump(us, clientNs, null));
        }
    }

    private static async Task Pump(Stream from, Stream to, RequestParser parser)
    {
        byte[] buf = new byte[16384];
        try
        {
            while (true)
            {
                int n = await from.ReadAsync(buf, 0, buf.Length);
                if (n <= 0) break;
                if (parser != null) parser.Feed(buf, n);
                await to.WriteAsync(buf, 0, n);
                await to.FlushAsync();
            }
        }
        catch { }
    }

    private static async Task<string> ReadHead(Stream s)
    {
        MemoryStream ms = new MemoryStream();
        byte[] b = new byte[1];
        while (ms.Length < 32768)
        {
            int n = await s.ReadAsync(b, 0, 1);
            if (n <= 0) return null;
            ms.WriteByte(b[0]);
            long len = ms.Length;
            if (len >= 4)
            {
                byte[] a = ms.GetBuffer();
                if (a[len - 4] == 13 && a[len - 3] == 10 && a[len - 2] == 13 && a[len - 1] == 10)
                    return Encoding.ASCII.GetString(a, 0, (int)len);
            }
        }
        return null;
    }

    private static Task WriteAscii(Stream s, string text)
    {
        byte[] b = Encoding.ASCII.GetBytes(text);
        return s.WriteAsync(b, 0, b.Length);
    }

    internal long OnRequestHead(string head, string host)
    {
        string[] lines = head.Split(new string[] { "\r\n" }, StringSplitOptions.None);
        string[] first = lines[0].Split(' ');
        if (first.Length < 2) return 0;
        string path = first[1];
        string auth = null;
        long contentLength = 0;
        for (int i = 1; i < lines.Length; i++)
        {
            int c = lines[i].IndexOf(':');
            if (c <= 0) continue;
            string name = lines[i].Substring(0, c).Trim();
            string value = lines[i].Substring(c + 1).Trim();
            if (name.Equals("authorization", StringComparison.OrdinalIgnoreCase)) auth = value;
            else if (name.Equals("content-length", StringComparison.OrdinalIgnoreCase)) long.TryParse(value, out contentLength);
        }
        Events.Enqueue("S\t" + host + "\t" + path);
        if (path.IndexOf("/gacha/redirect", StringComparison.Ordinal) >= 0) Events.Enqueue("R\t" + host + "\t" + path);
        if (path.IndexOf("/gacha/get_list", StringComparison.Ordinal) >= 0 && auth != null &&
            auth.StartsWith("Bearer ", StringComparison.OrdinalIgnoreCase))
            Events.Enqueue("T\t" + host + "\t" + auth.Substring(7).Trim());
        return contentLength;
    }
}

internal class RequestParser
{
    private readonly SpGachaProxy owner;
    private readonly string host;
    private readonly List<byte> buf = new List<byte>();
    private long skip;

    public RequestParser(SpGachaProxy owner, string host) { this.owner = owner; this.host = host; }

    public void Feed(byte[] data, int n)
    {
        for (int i = 0; i < n; i++)
        {
            if (skip > 0) { skip--; continue; }
            buf.Add(data[i]);
            int c = buf.Count;
            if (c >= 4 && buf[c - 4] == 13 && buf[c - 3] == 10 && buf[c - 2] == 13 && buf[c - 1] == 10)
            {
                string head = Encoding.ASCII.GetString(buf.ToArray());
                buf.Clear();
                skip = owner.OnRequestHead(head, host);
            }
            else if (c > 65536)
            {
                buf.Clear();
            }
        }
    }
}
'@

#region Hien thi (moi dong chu lay tu $script:Text, theo ngon ngu cua trang)
function Say([string]$Text = '', [string]$Color = 'Gray') { Write-Host $Text -ForegroundColor $Color }
function Say-Step([string]$Text) { Say; Say "==> $Text" 'Cyan' }
function Say-Ok([string]$Text) { Say "[OK] $Text" 'Green' }
function Say-Warn([string]$Text) { Say "[!] $Text" 'Yellow' }
function Say-Err([string]$Text) { Say "[X] $Text" 'Red' }
function Say-Dim([string]$Text) { Say "    $Text" 'DarkGray' }

function Wait-BeforeClose {
    if ($TimeoutSec -gt 0) { return }
    Say
    try { $null = Read-Host $script:Text.PressEnter } catch { }
}
#endregion

function Get-QueryValue {
    param([string]$Url, [string]$Name)
    $m = [regex]::Match($Url, "[?&]$Name=([^&#'\s]*)")
    if ($m.Success) { return [Uri]::UnescapeDataString($m.Groups[1].Value) }
    return $null
}

function Hide-Token {
    param([string]$Token)
    if (-not $Token) { return '' }
    if ($Token.Length -le 8) { return '****' }
    return $Token.Substring(0, 4) + '...' + $Token.Substring($Token.Length - 4)
}

#region Chung chi tam va proxy cuc bo
function Remove-OldCerts {
    foreach ($store in 'Cert:\CurrentUser\My', 'Cert:\CurrentUser\Root') {
        Get-ChildItem $store -ErrorAction SilentlyContinue |
            Where-Object { $_.FriendlyName -eq $script:CertName -or $_.Subject -eq "CN=$($script:CertName) CA" } |
            ForEach-Object {
                $cert = $_
                try {
                    if ($store -like '*\My') { Remove-Item $cert.PSPath -DeleteKey -ErrorAction Stop }
                    else { Remove-Item $cert.PSPath -ErrorAction Stop }
                }
                catch { Say-Dim ($script:Text.CertOldFail -f $cert.Thumbprint, $_.Exception.Message) }
            }
    }
}

function New-TempCertificates {
    $notAfter = (Get-Date).AddDays(2)
    $ca = New-SelfSignedCertificate -Subject "CN=$($script:CertName) CA" -FriendlyName $script:CertName `
        -CertStoreLocation 'Cert:\CurrentUser\My' -KeyAlgorithm RSA -KeyLength 2048 -HashAlgorithm SHA256 `
        -KeyUsage CertSign, CRLSign, DigitalSignature -KeyUsageProperty Sign `
        -TextExtension @('2.5.29.19={critical}{text}ca=1&pathlength=0') -NotAfter $notAfter
    $leaf = New-SelfSignedCertificate -Type SSLServerAuthentication -DnsName $script:GachaCertName `
        -Subject "CN=$($script:GachaCertName)" -FriendlyName $script:CertName -Signer $ca `
        -CertStoreLocation 'Cert:\CurrentUser\My' -KeyAlgorithm RSA -KeyLength 2048 -HashAlgorithm SHA256 `
        -NotAfter $notAfter

    $caPublic = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2 (, $ca.Export('Cert'))
    Remove-Item "Cert:\CurrentUser\My\$($ca.Thumbprint)" -DeleteKey

    if (-not $NoRootInstall) {
        Say $script:Text.CertPrompt 'Yellow'
        Say-Dim $script:Text.CertNote
        $root = New-Object System.Security.Cryptography.X509Certificates.X509Store('Root', 'CurrentUser')
        $root.Open('ReadWrite')
        try { $root.Add($caPublic) } finally { $root.Close() }
        Say-Ok $script:Text.CertDone
    }
    return @{ Leaf = $leaf; CaThumbprint = $caPublic.Thumbprint }
}

function Set-PacProxy {
    param([string]$PacUrl)
    $props = Get-ItemProperty $script:InetKey
    $saved = @{ AutoConfigURL = $props.AutoConfigURL; HasAutoConfig = ($null -ne $props.PSObject.Properties['AutoConfigURL']) }
    if ($saved.AutoConfigURL -match '^http://127\.0\.0\.1:\d+/sp\.pac') { $saved = @{ AutoConfigURL = $null; HasAutoConfig = $false } }
    Set-ItemProperty $script:InetKey -Name AutoConfigURL -Value $PacUrl
    Update-InternetSettings
    return $saved
}

function Restore-PacProxy {
    param($Saved)
    if (-not $Saved) { return }
    if ($Saved.HasAutoConfig) { Set-ItemProperty $script:InetKey -Name AutoConfigURL -Value $Saved.AutoConfigURL }
    else { Remove-ItemProperty $script:InetKey -Name AutoConfigURL -ErrorAction SilentlyContinue }
    Update-InternetSettings
}

function Update-InternetSettings {
    if (-not ('SpWinInet' -as [type])) {
        Add-Type -Name SpWinInet -Namespace '' -MemberDefinition '[DllImport("wininet.dll")] public static extern bool InternetSetOption(IntPtr h, int o, IntPtr b, int l);'
    }
    [void][SpWinInet]::InternetSetOption([IntPtr]::Zero, 39, [IntPtr]::Zero, 0)
    [void][SpWinInet]::InternetSetOption([IntPtr]::Zero, 37, [IntPtr]::Zero, 0)
}
#endregion

#region Bat khoa cua tung banner
function Test-GachaToken {
    param([string]$GachaHost, [string]$Token)
    if ($GachaHost -notmatch $script:GachaHostPattern) { return $null }
    try {
        $t = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
        $res = Invoke-RestMethod -Uri "https://$GachaHost$($script:ListPath)?page=1&cursor=&t=$t" `
            -Headers @{ Authorization = "Bearer $Token" } -TimeoutSec 20
        if ($res.code -ne 0 -or -not $res.data) { return $null }
        $rows = @($res.data.log_data)
        $name = if ($rows.Count -gt 0) { $rows[0].pool_type_name } else { $script:Text.NoRecords }
        return ($script:Text.Pages -f $name, $res.data.total_page)
    }
    catch {
        return $null
    }
}

function Receive-ProxyEvent {
    param([string]$Item)
    # Su kien tu proxy: "<loai>`t<host gacha>`t<gia tri>" (rieng E, X: "<loai>`t<loi>")
    $kind, $rest = $Item -split "`t", 2
    $gachaHost, $value = if ($kind -in 'S', 'R', 'T') { $rest -split "`t", 2 } else { $null, $rest }
    switch ($kind) {
        'S' { $script:RequestCount++ }
        'E' { }
        'X' {
            if (-not $script:ShownTlsError) {
                $script:ShownTlsError = $true
                Say-Err $script:Text.TlsError
            }
        }
        'R' {
            foreach ($k in 'role_id', 'world_id', 'region', 'user_id', 'timeoffset') {
                $v = Get-QueryValue $value $k
                if ($v) { $script:Meta[$k] = $v }
            }
            $pool = Get-QueryValue $value 'pool_id'
            if ($pool) { $script:PendingPool = $pool }
        }
        'T' {
            $token = $value
            if ($script:SeenTokens.ContainsKey($token)) { return }
            $script:SeenTokens[$token] = $true
            $info = $script:Text.NotVerified
            if (-not $NoVerify) {
                $info = Test-GachaToken $gachaHost $token
                if (-not $info) {
                    Say-Err ($script:Text.TokenBad -f (Hide-Token $token))
                    return
                }
            }
            $poolId = $script:PendingPool
            $script:PendingPool = $null
            if ($poolId) { $key = "p$poolId" }
            else { $script:UnknownCount++; $key = "pool_unknown$($script:UnknownCount)" }
            $rawOffset = [string]$script:Meta['timeoffset']
            $offset = if ($rawOffset -match '^-?\d+$') { [int]$rawOffset } else { $null }
            $script:Pools[$key] = @{
                Token      = $token
                Info       = $info
                PoolId     = $poolId
                RoleId     = $script:Meta['role_id']
                Region     = $script:Meta['region']
                GachaHost  = $gachaHost
                WorldId    = $script:Meta['world_id']
                TimeOffset = $offset
            }
            Say-Ok ($script:Text.PoolOk -f $key, $script:Meta['role_id'], $info)
        }
    }
}

# Chuoi dan vao web: uid|worldId|poolId1:token1|poolId2:token2|...
# Chi lay cac banner cung UID va server voi banner mo sau cung, va da biet pool_id.
function Get-ImportText {
    $uid = [string]$script:Meta['role_id']
    $world = [string]$script:Meta['world_id']
    $parts = @($uid, $world)
    foreach ($key in $script:Pools.Keys) {
        $p = $script:Pools[$key]
        if (-not $p.PoolId) { continue }
        if ($p.RoleId -ne $uid -or $p.WorldId -ne $world) { continue }
        $parts += "$($p.PoolId):$($p.Token)"
    }
    return ($parts -join '|')
}

function Wait-ForEnter {
    try { return ([Console]::KeyAvailable -and [Console]::ReadKey($true).Key -eq 'Enter') }
    catch { return $false }
}
#endregion

#region Luong chinh
Say '============================================================' 'DarkCyan'
Say "  $($script:Text.Title)" 'Cyan'
Say '============================================================' 'DarkCyan'

$proxySettings = (Get-ItemProperty $script:InetKey)
if ($proxySettings.ProxyEnable -eq 1) {
    Say-Warn ($script:Text.ProxyWarn -f $proxySettings.ProxyServer)
}

[System.Net.WebRequest]::DefaultWebProxy = New-Object System.Net.WebProxy
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$proxy = $null
$savedProxy = $null
$certs = $null
try {
    Say-Step $script:Text.StepPrepare
    Remove-OldCerts
    $certs = New-TempCertificates

    if (-not ('SpGachaProxy' -as [type])) { Add-Type -TypeDefinition $proxySource -Language CSharp }
    $proxy = New-Object SpGachaProxy($script:GachaHostPattern, $script:GachaPacPattern, $certs.Leaf)
    $proxy.Start()
    $savedProxy = Set-PacProxy "http://127.0.0.1:$($proxy.Port)/sp.pac?$([Guid]::NewGuid().ToString('N'))"
    Say-Ok ($script:Text.ProxyReady -f $proxy.Port)

    Say-Step $script:Text.StepGame
    Say $script:Text.GameIntro 'White'
    Say "  $($script:Text.Step1)" 'White'
    Say "  $($script:Text.Step2)" 'White'
    Say "  $($script:Text.Step3)" 'White'
    if ($TimeoutSec -gt 0) { Say-Dim ($script:Text.AutoStop -f $TimeoutSec) }
    Say-Dim $script:Text.Waiting

    $start = Get-Date
    $hinted = $false
    while ($true) {
        $ev = $null
        while ($proxy.Events.TryDequeue([ref]$ev)) { Receive-ProxyEvent $ev }
        if (Wait-ForEnter) { break }
        $elapsed = ((Get-Date) - $start).TotalSeconds
        if ($TimeoutSec -gt 0 -and $elapsed -ge $TimeoutSec) { break }
        if (-not $hinted -and $elapsed -gt 60 -and $script:RequestCount -eq 0) {
            $hinted = $true
            Say-Warn $script:Text.NoRequest
        }
        Start-Sleep -Milliseconds 300
    }
    $ev = $null
    while ($proxy.Events.TryDequeue([ref]$ev)) { Receive-ProxyEvent $ev }
}
catch {
    Say
    Say-Err ($script:Text.UnexpectedError -f $_.Exception.Message)
    Say-Dim ($_.InvocationInfo.PositionMessage)
    Say $script:Text.Support 'Yellow'
}
finally {
    Say
    Say-Dim $script:Text.Cleanup
    Restore-PacProxy $savedProxy
    if ($proxy) { $proxy.Stop() }
    if ($certs) {
        Remove-Item "Cert:\CurrentUser\My\$($certs.Leaf.Thumbprint)" -DeleteKey -ErrorAction SilentlyContinue
        if (-not $NoRootInstall) {
            Say $script:Text.CertRemovePrompt 'Yellow'
            Remove-Item "Cert:\CurrentUser\Root\$($certs.CaThumbprint)" -ErrorAction SilentlyContinue
        }
    }
    Say-Ok $script:Text.CleanupDone
}

if ($script:Pools.Count -eq 0) {
    Say
    Say-Err $script:Text.NoToken
    Say $script:Text.NoTokenHint 'Yellow'
    Say $script:Text.RunAgain 'Yellow'
}
else {
    $importText = Get-ImportText
    $poolCount = ($importText -split '\|').Count - 2
    Say-Step $script:Text.StepPaste
    Say ($script:Text.Account -f $script:Meta['role_id'], $script:Meta['world_id']) 'White'
    foreach ($key in $script:Pools.Keys) {
        $p = $script:Pools[$key]
        $note = ''
        if (-not $p.PoolId) { $note = " ($($script:Text.SkipUnknownPool))" }
        elseif ($p.RoleId -ne $script:Meta['role_id'] -or $p.WorldId -ne $script:Meta['world_id']) { $note = " ($($script:Text.SkipOtherAccount))" }
        Say-Dim "$key : $($p.Info)$note"
    }
    $copied = $false
    try { Set-Clipboard -Value $importText; $copied = $true } catch { }
    if ($copied) {
        Say-Ok ($script:Text.Copied -f $poolCount)
        Say $script:Text.PasteHint 'Green'
    }
    else {
        Say-Warn $script:Text.CopyFailed
        Say $importText 'White'
    }
    Say-Dim $script:Text.KeepPrivate
    if ($poolCount -lt 5) {
        Say-Warn ($script:Text.MissingBanners -f $poolCount)
    }
}
Wait-BeforeClose
#endregion
