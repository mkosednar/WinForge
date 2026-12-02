#region Tipi (.NET): element seznama z obveščanjem o spremembah + temna naslovna vrstica
# .NET tipa v isti PowerShell seji ni mogoče redefinirati. Zato ime imenskega prostora
# vsebuje hash izvorne kode: vsaka sprememba razreda dobi nov tip, ponovni Import-Module
# v isti seji pa nikoli ne uporabi zastarele različice.
$script:ItemType = $null
$script:NativeType = $null
$script:Branding = $null

function Initialize-WFItemType {
    if ($script:ItemType) { return }
    $src = @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
namespace __NS__ {
    public class Item : INotifyPropertyChanged {
        private bool _selected; private bool _selectable = true;
        private string _status = "", _statusKey = "", _name = "", _desc = "", _cat = "", _risk = "", _meta = "";
        public string Kind { get; set; }
        public string Id { get; set; }
        public string Risk { get; set; }
        public string StatusCode { get; set; }
        public bool Recommended { get; set; }
        public bool IsAction { get; set; }
        public string Icon { get; set; }
        public string Name { get { return _name; } set { _name = value; Raise("Name"); } }
        public string Description { get { return _desc; } set { _desc = value; Raise("Description"); } }
        public string Category { get { return _cat; } set { _cat = value; Raise("Category"); } }
        public string RiskText { get { return _risk; } set { _risk = value; Raise("RiskText"); } }
        public string Meta { get { return _meta; } set { _meta = value; Raise("Meta"); } }
        public bool Selected { get { return _selected; } set { if (_selected != value) { _selected = value; Raise("Selected"); var h = SelectedChanged; if (h != null) h(this, EventArgs.Empty); } } }
        // En skupen dogodek samo ob spremembi izbire: PowerShell se tako ne kliče ob vsaki spremembi besedila ali stanja.
        public static event EventHandler SelectedChanged;
        public bool Selectable { get { return _selectable; } set { _selectable = value; Raise("Selectable"); } }
        public string Status { get { return _status; } set { _status = value; Raise("Status"); } }
        public string StatusKey { get { return _statusKey; } set { _statusKey = value; Raise("StatusKey"); } }
        public event PropertyChangedEventHandler PropertyChanged;
        private void Raise(string n) { var h = PropertyChanged; if (h != null) h(this, new PropertyChangedEventArgs(n)); }
    }
    public static class Native {
        [DllImport("dwmapi.dll")] private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] private static extern int SetCurrentProcessExplicitAppUserModelID(string appId);
        // Lasten AppUserModelID: opravilna vrstica okna ne združi s PowerShellom in prikaže ikono WinForge.
        public static void SetAppId(string appId) { SetCurrentProcessExplicitAppUserModelID(appId); }
        public static void SetDarkTitleBar(IntPtr hwnd, bool dark) {
            int v = dark ? 1 : 0;
            if (DwmSetWindowAttribute(hwnd, 20, ref v, 4) != 0) DwmSetWindowAttribute(hwnd, 19, ref v, 4);
        }
    }
    // "Masonry" razporeditev: vsak element gre v trenutno najkrajši stolpec,
    // širina stolpcev se prilagodi razpoložljivemu prostoru - brez praznin pod krajšimi skupinami.
    // Če je SpanTall vklopljen, se skupina, ki je sama višja od povprečne višine stolpca
    // (npr. 26 nadzornih plošč), raztegne čez celotno širino (gumbi v njej v več stolpcih) - sicer bi
    // en stolpec štrlel daleč pod ostale. Pri malo skupinah gre čez širino tudi skupina, ki je izrazito
    // višja od ostalih (npr. Posodobitve med Popravili), da pod nižjimi ne ostanejo velike luknje.
    // Široke skupine na začetku kataloga ostanejo na vrhu (Debloat: Microsoft, nato Xbox),
    // ostale široke skupine pa gredo pod stolpce.
    public class MasonryPanel : System.Windows.Controls.Panel {
        public double MinColumnWidth = 250;
        public double Gap = 12;
        public bool SpanTall = false;
        public bool SpanAll = false;   // vsaka skupina čez vso širino (gumbi v enotni mreži stolpcev)
        public bool Rows = false;      // kartice po vrsticah, v vsaki vrstici enako visoke
        private bool[] _span = new bool[0];
        private int Columns(double width) { return Math.Max(1, (int)Math.Floor((width + Gap) / (MinColumnWidth + Gap))); }
        private static int Shortest(double[] h) { int i = 0; for (int k = 1; k < h.Length; k++) if (h[k] < h[i] - 0.5) i = k; return i; }
        private bool IsSpan(int k) { return k < _span.Length && _span[k]; }
        private static readonly System.Windows.Rect Hidden = new System.Windows.Rect(0, 0, 0, 0);
        // Razporedi otroke; če arrange == true, jih tudi postavi. Vrne skupno višino.
        private double Layout(double width, bool arrange) {
            int cols = Columns(width);
            double colW = (width - Gap * (cols - 1)) / cols;
            int n = InternalChildren.Count;
            if (Rows) {
                double ry = 0; double rowH = 0;
                System.Collections.Generic.List<int> vis = new System.Collections.Generic.List<int>();
                for (int k = 0; k < n; k++) { if (InternalChildren[k].DesiredSize.Height > 0) vis.Add(k); else if (arrange) InternalChildren[k].Arrange(Hidden); }
                for (int v = 0; v < vis.Count; v += cols) {
                    rowH = 0;
                    for (int q = v; q < Math.Min(vis.Count, v + cols); q++) { double dh = InternalChildren[vis[q]].DesiredSize.Height; if (dh > rowH) rowH = dh; }
                    if (arrange) for (int q = v; q < Math.Min(vis.Count, v + cols); q++) InternalChildren[vis[q]].Arrange(new System.Windows.Rect((q - v) * (colW + Gap), ry, colW, rowH));
                    ry += rowH + Gap;
                }
                return Math.Max(0, ry - Gap);
            }
            double y = 0;
            int k0 = 0;
            for (; k0 < n; k0++) {
                System.Windows.UIElement c = InternalChildren[k0];
                if (c.DesiredSize.Height <= 0) { if (arrange) c.Arrange(Hidden); continue; }
                if (!IsSpan(k0)) break;
                if (arrange) c.Arrange(new System.Windows.Rect(0, y, width, c.DesiredSize.Height));
                y += c.DesiredSize.Height + Gap;
            }
            double[] h = new double[cols];
            for (int j = 0; j < cols; j++) h[j] = y;
            for (int k = k0; k < n; k++) {
                if (IsSpan(k)) continue;
                System.Windows.UIElement c = InternalChildren[k];
                if (c.DesiredSize.Height <= 0) { if (arrange) c.Arrange(Hidden); continue; }
                int i = Shortest(h);
                if (arrange) c.Arrange(new System.Windows.Rect(i * (colW + Gap), h[i], colW, c.DesiredSize.Height));
                h[i] += c.DesiredSize.Height + Gap;
            }
            foreach (double v in h) if (v > y) y = v;
            for (int k = k0; k < n; k++) {
                if (!IsSpan(k)) continue;
                System.Windows.UIElement c = InternalChildren[k];
                if (c.DesiredSize.Height <= 0) { if (arrange) c.Arrange(Hidden); continue; }
                if (arrange) c.Arrange(new System.Windows.Rect(0, y, width, c.DesiredSize.Height));
                y += c.DesiredSize.Height + Gap;
            }
            return Math.Max(0, y - Gap);
        }
        protected override System.Windows.Size MeasureOverride(System.Windows.Size available) {
            double width = double.IsInfinity(available.Width) ? 1000 : available.Width;
            int cols = Columns(width);
            double colW = (width - Gap * (cols - 1)) / cols;
            int n = InternalChildren.Count;
            _span = new bool[n];
            double total = 0; int visible = 0;
            foreach (System.Windows.UIElement c in InternalChildren) {
                c.Measure(new System.Windows.Size(colW, double.PositiveInfinity));
                if (c.DesiredSize.Height > 0) { total += c.DesiredSize.Height + Gap; visible++; }
            }
            if (SpanAll) {
                for (int k = 0; k < n; k++) { _span[k] = true; InternalChildren[k].Measure(new System.Windows.Size(width, double.PositiveInfinity)); }
            }
            else if (SpanTall && cols > 1 && visible > 1) {
                double ideal = total / cols;
                double[] narrow = new double[n];
                for (int k = 0; k < n; k++) narrow[k] = InternalChildren[k].DesiredSize.Height;
                for (int k = 0; k < n; k++) if (narrow[k] > ideal) _span[k] = true;
                // Malo ozkih skupin: izrazito višja od ostalih gre čez širino (Popravila: Posodobitve).
                System.Collections.Generic.List<double> hs = new System.Collections.Generic.List<double>();
                for (int k = 0; k < n; k++) if (!_span[k] && narrow[k] > 0) hs.Add(narrow[k]);
                if (hs.Count > 1 && hs.Count <= cols + 1) {
                    hs.Sort();
                    double med = hs[hs.Count / 2];
                    for (int k = 0; k < n; k++) if (!_span[k] && narrow[k] > med * 1.5) _span[k] = true;
                }
                for (int k = 0; k < n; k++) if (_span[k]) InternalChildren[k].Measure(new System.Windows.Size(width, double.PositiveInfinity));
            }
            return new System.Windows.Size(width, Layout(width, false));
        }
        protected override System.Windows.Size ArrangeOverride(System.Windows.Size final) {
            Layout(final.Width, true);
            return final;
        }
    }
    // Pogled Gumbi: vsaka skupina čez vso širino, gumbi v enotni mreži – brez praznin, vse poravnano.
    public class GroupMasonryPanel : MasonryPanel { public GroupMasonryPanel() { SpanAll = true; } }
    // Kartice z informacijami o sistemu: po vrsticah, v vrstici enako visoke.
    public class WideMasonryPanel : MasonryPanel { public WideMasonryPanel() { MinColumnWidth = 440; Gap = 14; Rows = true; } }
    // Gumbi znotraj skupine: v ozkem stolpcu en pod drugim, v široki (raztegnjeni) skupini v več stolpcih.
    public class TileGrid : System.Windows.Controls.Panel {
        public double MinItemWidth = 300;
        public double HGap = 8;
        private int Columns(double width) { return double.IsInfinity(width) ? 1 : Math.Max(1, (int)Math.Floor((width + HGap) / (MinItemWidth + HGap))); }
        private double Layout(double width, bool arrange) {
            int cols = Columns(width);
            double itemW = double.IsInfinity(width) ? double.PositiveInfinity : (width - HGap * (cols - 1)) / cols;
            double y = 0;
            int n = InternalChildren.Count;
            for (int start = 0; start < n; start += cols) {
                double rowH = 0;
                for (int k = start; k < Math.Min(n, start + cols); k++) { double dh = InternalChildren[k].DesiredSize.Height; if (dh > rowH) rowH = dh; }
                if (arrange) {
                    for (int k = start; k < Math.Min(n, start + cols); k++)
                        InternalChildren[k].Arrange(new System.Windows.Rect((k - start) * (itemW + HGap), y, itemW, rowH));
                }
                y += rowH;
            }
            return y;
        }
        protected override System.Windows.Size MeasureOverride(System.Windows.Size available) {
            int cols = Columns(available.Width);
            double itemW = double.IsInfinity(available.Width) ? double.PositiveInfinity : (available.Width - HGap * (cols - 1)) / cols;
            double maxW = 0;
            foreach (System.Windows.UIElement c in InternalChildren) {
                c.Measure(new System.Windows.Size(itemW, double.PositiveInfinity));
                if (c.DesiredSize.Width > maxW) maxW = c.DesiredSize.Width;
            }
            double w = double.IsInfinity(available.Width) ? maxW : available.Width;
            return new System.Windows.Size(w, Layout(available.Width, false));
        }
        protected override System.Windows.Size ArrangeOverride(System.Windows.Size final) {
            Layout(final.Width, true);
            return final;
        }
    }
}
'@
    $sha = [Security.Cryptography.SHA1]::Create()
    $hash = -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($src))[0..4] | ForEach-Object { $_.ToString('x2') })
    $ns = "WinForge.T$hash"
    if (-not ("$ns.Item" -as [type])) {
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
        Add-Type -TypeDefinition $src.Replace('__NS__', $ns) -ReferencedAssemblies PresentationFramework, PresentationCore, WindowsBase, System.Xaml
    }
    $script:ItemType = "$ns.Item" -as [type]
    $script:NativeType = "$ns.Native" -as [type]
    $script:MasonryType = "$ns.MasonryPanel" -as [type]
    $script:WideMasonryType = "$ns.WideMasonryPanel" -as [type]
    $script:GroupMasonryType = "$ns.GroupMasonryPanel" -as [type]
    $script:TileGridType = "$ns.TileGrid" -as [type]
}

function Test-WFIsItem($Object) { $null -ne $Object -and $script:ItemType.IsInstanceOfType($Object) }
#endregion

#region Konstante
$script:TabKinds = @('Apps', 'Tweaks', 'Debloat', 'Repairs')
$script:KindSingular = @{ Apps = 'App'; Tweaks = 'Tweak'; Debloat = 'Debloat'; Repairs = 'Repair' }
$script:Palettes = @{
    dark  = @{
        'B.Bg' = '#0F1115'; 'B.Side' = '#0B0D11'; 'B.Surface' = '#171A21'; 'B.Surface2' = '#1F232C'; 'B.Border' = '#2A2F3A'
        'B.Hover' = '#232834'; 'B.Text' = '#E8EAF0'; 'B.Muted' = '#9AA3B2'; 'B.Accent' = '#5B8CFF'; 'B.AccentSoft' = '#1C2A4A'
        'B.OnAccent' = '#FFFFFF'; 'B.Good' = '#4ADE80'; 'B.GoodSoft' = '#14301F'; 'B.Warn' = '#FBBF24'; 'B.WarnSoft' = '#3A2E10'
        'B.Bad' = '#F87171'; 'B.BadSoft' = '#3B1717'; 'B.Thumb' = '#3A4150'; 'B.LogBg' = '#0A0C10'; 'B.LogText' = '#C9D1DE'
    }
    light = @{
        'B.Bg' = '#F4F6FA'; 'B.Side' = '#FFFFFF'; 'B.Surface' = '#FFFFFF'; 'B.Surface2' = '#F1F4F9'; 'B.Border' = '#E2E7EF'
        'B.Hover' = '#F6F9FE'; 'B.Text' = '#111827'; 'B.Muted' = '#64748B'; 'B.Accent' = '#2563EB'; 'B.AccentSoft' = '#E7EEFE'
        'B.OnAccent' = '#FFFFFF'; 'B.Good' = '#15803D'; 'B.GoodSoft' = '#DCFCE7'; 'B.Warn' = '#B45309'; 'B.WarnSoft' = '#FEF3C7'
        'B.Bad' = '#B91C1C'; 'B.BadSoft' = '#FEE2E2'; 'B.Thumb' = '#C7CFDB'; 'B.LogBg' = '#0F172A'; 'B.LogText' = '#CBD5E1'
    }
}
#endregion

#region Elementi, besedila in stanja
# Vse gre prek Write-WFLog: ta shrani ključ prevoda + argumente, da se dnevnik ob menjavi jezika prevede.
function Write-WFUiLog([string]$Text, [string]$Level = 'Info') { Write-WFLog $Text $Level }

function Add-WFLogEntries {
    $entry = $null
    $sb = New-Object System.Text.StringBuilder
    while ($script:LogQueue.TryDequeue([ref]$entry)) {
        [void]$script:LogEntries.Add($entry)
        [void]$sb.AppendLine((Format-WFLogEntry $entry))
    }
    # Hranimo zadnjih 2000 vnosov.
    if ($script:LogEntries.Count -gt 2000) { $script:LogEntries.RemoveRange(0, $script:LogEntries.Count - 2000); Update-WFLogText; return }
    if ($sb.Length -gt 0) { $script:UI.LogBox.AppendText($sb.ToString()); $script:UI.LogBox.ScrollToEnd(); Update-WFLogLastLine }
}

function Update-WFLogLastLine {
    if ($script:LogEntries.Count -gt 0) { $script:UI.LogLastLine.Text = Format-WFLogEntry $script:LogEntries[$script:LogEntries.Count - 1] }
}

function Switch-WFLog {
    <# Zloži/razširi dnevnik; zložen v glavi pokaže zadnjo vrstico. #>
    param([Nullable[bool]]$Expand)
    $ui = $script:UI
    $open = if ($null -ne $Expand) { [bool]$Expand } else { $ui.LogBox.Visibility -ne 'Visible' }
    $ui.LogBox.Visibility = if ($open) { 'Visible' } else { 'Collapsed' }
    $ui.LogLastLine.Visibility = if ($open) { 'Collapsed' } else { 'Visible' }
    $ui.BtnLogToggle.Content = [string][char]$(if ($open) { 0xE70D } else { 0xE70E })
    Update-WFLogLastLine
}

function Update-WFResponsive {
    <#
    Prilagoditev vidni velikosti okna:
      ozko (< 1260 px): gumbi samo z ikonami, ožje iskanje in panel s podrobnostmi
      nizko (< 760 px): nižji dnevnik, brez vrstice s sistemskimi podatki
    #>
    $ui = $script:UI
    $w = $ui.Window.ActualWidth; $h = $ui.Window.ActualHeight
    if ($w -le 0) { return }
    $narrow = $w -lt 1260
    $short = $h -lt 760
    foreach ($n in 'ViewListText', 'ViewTilesText', 'RecText', 'ClearText', 'LoadText', 'SaveText') {
        $ui[$n].Visibility = if ($narrow) { 'Collapsed' } else { 'Visible' }
    }
    $ui.SearchBox.Width = if ($narrow) { 190 } else { 240 }
    $script:DetailWidth = if ($w -lt 1180) { 300 } else { 360 }
    Set-WFDetailVisible ([bool]$script:DetailItem)
    $ui.LogBox.Height = if ($short) { 74 } else { 110 }
    $ui.SysInfo.Visibility = if ($short) { 'Collapsed' } else { 'Visible' }
}

function Update-WFLogText {
    <# Ponovno izriše celoten dnevnik v trenutnem jeziku. #>
    $sb = New-Object System.Text.StringBuilder
    foreach ($e in $script:LogEntries) { [void]$sb.AppendLine((Format-WFLogEntry $e)) }
    $script:UI.LogBox.Text = $sb.ToString()
    $script:UI.LogBox.ScrollToEnd()
    Update-WFLogLastLine
}

function Get-WFItemMeta {
    param([string]$Kind, $Entry)
    switch ($Kind) {
        'Apps' {
            $pkg = Get-WFPackageId $Entry $script:Settings.source
            if (-not $pkg) { $pkg = '-' }
            '{0}: {1}  ·  {2}' -f $script:Settings.source, $pkg, (Get-WFProp $Entry 'publisher' '')
        }
        'Tweaks'  {
            $n = [ordered]@{}
            foreach ($a in @($Entry.actions)) { $t = [string]$a.type; if ($n.Contains($t)) { $n[$t]++ } else { $n[$t] = 1 } }
            (@(foreach ($t in $n.Keys) { '{0}: {1}' -f (Get-WFRawString "act.$t"), $n[$t] })) -join '  ·  '
        }
        'Debloat' { $Entry.id }
        'Repairs' { Get-WFProp $Entry 'command' '' }
    }
}

function Update-WFItemStatusText {
    param($Item)
    $code = $Item.StatusCode
    if (-not $code) { $Item.Status = ''; $Item.StatusKey = 'na'; return }
    $key = 'none'
    $textKey = "st.$code"
    switch ($Item.Kind) {
        'Tweaks'  { $key = @{ Applied = 'good'; NotApplied = 'none'; Partial = 'partial'; NotApplicable = 'na'; Checking = 'na' }[$code] }
        'Apps'    {
            if ($code -eq 'Update') {
                $u = $script:AppUpdates[$Item.Id]
                $Item.Status = $(if ($u) { tr 'st.UpdateTo' $u.Available } else { tr 'st.Update' })
                $Item.StatusKey = 'update'
                return
            }
            if ($code -eq 'Installed') { $textKey = 'st.UpToDate' }
            $key = @{ Installed = 'good'; NotInstalled = 'none'; NoWinget = 'na'; NoChoco = 'na'; NotInChoco = 'na'; NotInWinget = 'na'; WebOnly = 'na'; Checking = 'na' }[$code] }
        'Debloat' {
            $key = @{ Installed = 'none'; Removed = 'good'; Checking = 'na' }[$code]
            if ($code -eq 'Installed') { $textKey = 'st.Present' }
        }
    }
    $Item.Status = Get-WFRawString $textKey
    $Item.StatusKey = $key
}

function Set-WFItemStatus {
    param($Item, [string]$Code)
    $Item.StatusCode = $Code
    Update-WFItemStatusText $Item
}

function Update-WFItemText {
    param($Item)
    Update-WFItemTexts @($Item)
}

function Update-WFItemTexts {
    <# Besedila (ime, opis, kategorija, tveganje, meta, stanje) za več elementov hkrati.
       Vse je v eni zanki brez klicev funkcij za vsak element: klic funkcije v PowerShellu stane
       ~0,4 ms, kar je pri ~450 elementih ob zagonu in menjavi jezika pomenilo več sekund. #>
    param([object[]]$Items, [switch]$Fresh)
    if (-not $script:Strings) { Initialize-WFStrings }
    $lang = $script:Lang
    $str = $script:Strings[$lang]; $en = $script:Strings['en']
    $settingsVar = Get-Variable -Name Settings -Scope Script -ErrorAction SilentlyContinue
    $source = if ($settingsVar -and $settingsVar.Value) { $settingsVar.Value.source } else { 'winget' }
    $checking = $str['st.Checking']; if ($null -eq $checking) { $checking = $en['st.Checking'] }
    foreach ($Item in $Items) {
        $e = $script:CatalogById[$Item.Kind][$Item.Id]
        $ep = $e.PSObject.Properties   # strogi način: neobvezna polja beremo prek Properties
        foreach ($f in 'name', 'description') {
            $q = $ep[$f]; $v = if ($q) { $q.Value } else { $null }; $t = ''
            if ($v -is [string]) { $t = $v }
            elseif ($null -ne $v) {
                foreach ($l in $lang, 'en', 'sl') { $q = $v.PSObject.Properties[$l]; if ($q -and $q.Value) { $t = $q.Value; break } }
            }
            if ($f -eq 'name') { $Item.Name = [string]$t } else { $Item.Description = [string]$t }
        }
        $k = "cat.$($e.category)"; $t = $str[$k]; if ($null -eq $t) { $t = $en[$k] }; if ($null -eq $t) { $t = $k }
        $Item.Category = $t
        if ($Item.Risk) { $k = "risk.$($Item.Risk)"; $t = $str[$k]; if ($null -eq $t) { $t = $en[$k] }; if ($null -eq $t) { $t = $k }; $Item.RiskText = $t }
        else { $Item.RiskText = '' }
        switch ($Item.Kind) {
            'Apps' {
                $pkg = if ($source -eq 'choco') { if ($ep['choco']) { [string]$e.choco } else { '' } } elseif ($ep['winget']) { [string]$e.winget } else { $e.id }
                if (-not $pkg) { $pkg = '-' }
                $Item.Meta = '{0}: {1}  ·  {2}' -f $source, $pkg, $(if ($ep['publisher']) { [string]$e.publisher } else { '' })
            }
            'Tweaks' {
                $n = [ordered]@{}
                foreach ($a in @($e.actions)) { $ty = [string]$a.type; if ($n.Contains($ty)) { $n[$ty]++ } else { $n[$ty] = 1 } }
                $Item.Meta = (@(foreach ($ty in $n.Keys) { $k = "act.$ty"; $t = $str[$k]; if ($null -eq $t) { $t = $en[$k] }; if ($null -eq $t) { $t = $ty }; '{0}: {1}' -f $t, $n[$ty] })) -join '  ·  '
            }
            'Debloat' { $Item.Meta = $e.id }
            'Repairs' { $Item.Meta = if ($ep['command']) { [string]$e.command } else { '' } }
        }
        # Stanje: ob ustvarjanju je vedno "Preverjam" ali prazno - brez klica funkcije.
        if ($Fresh -and -not $Item.StatusCode) { $Item.Status = ''; $Item.StatusKey = 'na' }
        elseif ($Fresh -and $Item.StatusCode -eq 'Checking') { $Item.Status = $checking; $Item.StatusKey = 'na' }
        else { Update-WFItemStatusText $Item }
    }
}

# Ikone (Segoe MDL2 Assets) za klasične plošče, po cilju "open" iz repairs.json.
$script:BulkSelect = $false
$script:PanelIcons = @{
    'compmgmt.msc' = 0xE977; 'control' = 0xE713; 'ncpa.cpl' = 0xE839; 'services.msc' = 0xE912
    'devmgmt.msc' = 0xE772; 'diskmgmt.msc' = 0xEDA2; 'eventvwr.msc' = 0xE81C; 'taskschd.msc' = 0xE787
    'appwiz.cpl' = 0xE71D; 'sysdm.cpl' = 0xE770; 'powercfg.cpl' = 0xE945; 'mmsys.cpl' = 0xE767
    'main.cpl' = 0xE962; 'intl.cpl' = 0xE774; 'timedate.cpl' = 0xE823; 'firewall.cpl' = 0xEA18
    'wscui.cpl' = 0xE72E; 'rstrui.exe' = 0xE777; 'shell:::{A8A91A66-3A7D-4424-8D24-04E180695C7A}' = 0xE749
    'lusrmgr.msc' = 0xE716; 'gpedit.msc' = 0xE8F1; 'regedit.exe' = 0xE943; 'msinfo32.exe' = 0xE946
    'resmon.exe' = 0xE9D9; 'ms-settings:activation' = 0xE8D7; 'mmc.exe' = 0xE8A9
}

function New-WFGuiItems {
    param([string]$Kind)
    $col = [Activator]::CreateInstance([System.Collections.ObjectModel.ObservableCollection`1].MakeGenericType($script:ItemType))
    $script:CatalogById[$Kind] = @{}
    $list = New-Object System.Collections.Generic.List[object]
    $status = if ($Kind -eq 'Repairs') { '' } else { 'Checking' }
    foreach ($c in Get-WFCatalog -Kind $Kind) {
        $script:CatalogById[$Kind][$c.id] = $c
        $i = [Activator]::CreateInstance($script:ItemType)
        $i.Kind = $Kind; $i.Id = $c.id
        $p = $c.PSObject.Properties
        $i.Risk = if ($p['risk']) { [string]$c.risk } else { '' }
        $i.Recommended = [bool]($p['recommended'] -and $c.recommended)
        $i.StatusCode = $status
        $openTarget = if ($Kind -eq 'Repairs' -and $p['open']) { [string]$c.open } else { '' }
        if ($openTarget) {
            # Plošče niso izbira, ampak gumbi: brez potrditvenega polja, z ikono; klik jih odpre.
            $i.Selectable = $false; $i.IsAction = $true
            $glyph = if ($script:PanelIcons.ContainsKey($openTarget)) { $script:PanelIcons[$openTarget] } else { 0xE8A7 }
            $i.Icon = [string][char]$glyph
        }
        $list.Add($i)
    }
    Update-WFItemTexts $list.ToArray() -Fresh
    foreach ($i in $list) { $col.Add($i) }
    , $col
}

function Test-WFFilter {
    param($Item)
    # Stanje
    switch ($script:StatusFilter) {
        'selected'    { if (-not $Item.Selected) { return $false } }
        'done'        { if ($Item.StatusKey -notin 'good', 'update') { return $false } }
        'updates'     { if ($Item.StatusKey -ne 'update') { return $false } }
        'todo'        { if ($Item.StatusKey -notin 'none', 'partial') { return $false } }
        'recommended' { if (-not $Item.Recommended) { return $false } }
        'essential'   { if (-not (Test-WFEssential $Item)) { return $false } }
    }
    # Kategorija (ključ iz kataloga, neodvisen od jezika)
    if ($script:CategoryFilter -and $script:CatalogById[$Item.Kind][$Item.Id].category -ne $script:CategoryFilter) { return $false }
    # Iskanje
    $f = $script:FilterText
    if (-not $f) { return $true }
    foreach ($v in @($Item.Name, $Item.Description, $Item.Id, $Item.Category, $Item.Meta)) {
        if ($v -and $v.IndexOf($f, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
    }
    $false
}

function Update-WFViews {
    <# Osveži samo pogled trenutne strani (ostali se osvežijo ob preklopu nanje). Filter v PowerShellu se
       uporabi le, ko je kaj filtrirano - sicer bi se za vsak element ob vsakem osveževanju klical skript. #>
    if ($script:Views.ContainsKey($script:Page)) {
        $v = $script:Views[$script:Page]
        $needed = $script:StatusFilter -ne 'all' -or $script:CategoryFilter -or $script:FilterText
        $want = if ($needed) { $script:FilterPredicate } else { $null }
        if ($v.Filter -ne $want) { $v.Filter = $want } else { $v.Refresh() }
    }
    Update-WFSelectAllButton
}

function Set-WFStatusFilter {
    param([string]$Filter)
    $script:StatusFilter = $Filter
    Update-WFViews
}

function Test-WFEssential {
    <# Aplikacija iz izbora za čisto namestitev Windows (polje "essential" v katalogu). #>
    param($Item)
    [bool](Get-WFProp $script:CatalogById[$Item.Kind][$Item.Id] 'essential' $false)
}

function Get-WFVisibleCandidates {
    <# Prikazani elementi, ki jih je smiselno izbrati (izbirni in še ne uveljavljeni/nameščeni). #>
    if (-not $script:Views.ContainsKey($script:Page)) { return @() }
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($i in $script:Views[$script:Page]) { if ($i.Selectable -and $i.StatusKey -ne 'good') { $list.Add($i) } }
    # Brez vejice: klicatelji uporabljajo @(...). Z vejico bi prazen seznam postal en element (prazen seznam),
    # Where-Object { $_.Selected } pa bi v strogem načinu sprožil napako in zaprl WinForge.
    $list.ToArray()
}

function Select-WFVisible {
    <# Označi vse / Odznači vse: preklop za elemente, ki jih prikazujejo trenutni filtri. #>
    if (-not $script:Views.ContainsKey($script:Page)) { return }
    $cand = @(Get-WFVisibleCandidates)
    $allOn = $cand.Count -gt 0 -and -not @($cand | Where-Object { -not $_.Selected }).Count
    $script:BulkSelect = $true
    try {
        if ($allOn) { foreach ($i in $script:Views[$script:Page]) { $i.Selected = $false } }
        else { foreach ($i in $cand) { $i.Selected = $true } }
    } finally { $script:BulkSelect = $false }
    Update-WFSelCount
    Update-WFStatusCounts
    Update-WFSelectAllButton
}

function Update-WFSelectAllButton {
    <# Besedilo/ikona gumba: "Označi vse" ali "Odznači vse" glede na prikazane elemente. #>
    $ui = $script:UI
    if (-not $ui -or -not $ui.RecText) { return }
    $cand = @(Get-WFVisibleCandidates)
    $allOn = $cand.Count -gt 0 -and -not @($cand | Where-Object { -not $_.Selected }).Count
    $ui.RecText.SetResourceReference([Windows.Controls.TextBlock]::TextProperty, $(if ($allOn) { 'ui.btn.deselectAll' } else { 'ui.btn.selectAll' }))
    $ui.RecIcon.Text = [string][char]$(if ($allOn) { 0xE8E6 } else { 0xE762 })
    $ui.BtnRecommended.SetResourceReference([Windows.Controls.Button]::ToolTipProperty, $(if ($allOn) { 'ui.btn.deselectAllTip' } else { 'ui.btn.selectAllTip' }))
}

function Update-WFStatusCounts {
    <# Števila v seznamu "Prikaži" (osvežijo se ob odprtju, po osvežitvi stanja in ob izbiri). #>
    $ui = $script:UI
    if (-not $script:Items.ContainsKey($script:Page)) { return }
    # Vsa števila v enem prehodu (cevovodi Where-Object so pri stotinah elementov opazno počasni).
    $c = @{ all = 0; selected = 0; done = 0; updates = 0; todo = 0; recommended = 0; essential = 0 }
    $cat = $script:CatalogById[$script:Page]
    foreach ($i in $script:Items[$script:Page]) {
        $c.all++
        if ($i.Selected) { $c.selected++ }
        $k = $i.StatusKey
        if ($k -eq 'good' -or $k -eq 'update') { $c.done++ }
        if ($k -eq 'update') { $c.updates++ }
        if ($k -eq 'none' -or $k -eq 'partial') { $c.todo++ }
        if ($i.Recommended) { $c.recommended++ }
        $e = $cat[$i.Id]
        if ($e.PSObject.Properties['essential'] -and $e.essential) { $c.essential++ }
    }
    foreach ($ci in $ui.StatusCombo.Items) {
        $n = $c[[string]$ci.Tag]
        $label = ([string]$ci.Content) -replace '\s+\(\d+\)$', ''
        $ci.Content = '{0}  ({1})' -f $label, $n
    }
}

function Update-WFFilterBar {
    <# Oba spustna seznama (kategorija, prikaz) glede na stran (ob menjavi strani ali jezika). #>
    $ui = $script:UI
    $page = $script:Page
    if ($page -in $script:SpecialPages) { $ui.FilterBar.Visibility = 'Collapsed'; return }
    $ui.FilterBar.Visibility = 'Visible'

    # Prikaz (stanje): možnosti so odvisne od strani; "Nameščeno/Ni nameščeno" le, kjer ima to smisel.
    $labels = @{ Apps = @('st.Installed', 'st.NotInstalled'); Tweaks = @('st.Applied', 'st.NotApplied'); Debloat = @('st.Removed', 'st.Present') }
    $opts = New-Object System.Collections.Generic.List[object]
    $opts.Add(@('all', (tr 'ui.filter.all')))
    $opts.Add(@('selected', (tr 'ui.filter.selected')))
    if ($labels.ContainsKey($page)) { $opts.Add(@('done', (tr $labels[$page][0]))); $opts.Add(@('todo', (tr $labels[$page][1]))) }
    if ($page -eq 'Apps') { $opts.Add(@('updates', (tr 'ui.filter.updates'))) }
    $hasEssential = $false; $hasRecommended = $false
    foreach ($i in $script:Items[$page]) {
        if ($i.Recommended) { $hasRecommended = $true }
        $e = $script:CatalogById[$page][$i.Id]
        if ($e.PSObject.Properties['essential'] -and $e.essential) { $hasEssential = $true }
        if ($hasEssential -and $hasRecommended) { break }
    }
    if ($hasEssential) { $opts.Add(@('essential', (tr 'ui.filter.essential'))) }
    if ($hasRecommended) { $opts.Add(@('recommended', (tr 'ui.filter.recommended'))) }
    $script:UpdatingCats = $true
    try {
        $ui.StatusCombo.Items.Clear()
        $selS = $null
        foreach ($o in $opts) {
            $ci = New-Object Windows.Controls.ComboBoxItem
            $ci.Tag = $o[0]; $ci.Content = $o[1]
            [void]$ui.StatusCombo.Items.Add($ci)
            if ($o[0] -eq $script:StatusFilter) { $selS = $ci }
        }
        if (-not $selS) { $selS = $ui.StatusCombo.Items[0]; $script:StatusFilter = 'all' }
        $ui.StatusCombo.SelectedItem = $selS
    } finally { $script:UpdatingCats = $false }
    Update-WFStatusCounts

    # Kategorije: spustni seznam s številom elementov (v vrstnem redu kataloga)
    $counts = [ordered]@{}
    foreach ($i in $script:Items[$page]) {
        $k = $script:CatalogById[$page][$i.Id].category
        if ($counts.Contains($k)) { $counts[$k]++ } else { $counts[$k] = 1 }
    }
    $script:UpdatingCats = $true
    try {
        $ui.CatCombo.Items.Clear()
        $all = New-Object Windows.Controls.ComboBoxItem
        $all.Content = '{0}  ({1})' -f (tr 'ui.filter.cats'), @($script:Items[$page]).Count
        $all.Tag = ''
        [void]$ui.CatCombo.Items.Add($all)
        $sel = $all
        foreach ($k in $counts.Keys) {
            $ci = New-Object Windows.Controls.ComboBoxItem
            $ci.Content = '{0}  ({1})' -f (tr "cat.$k"), $counts[$k]
            $ci.Tag = $k
            [void]$ui.CatCombo.Items.Add($ci)
            if ($k -eq $script:CategoryFilter) { $sel = $ci }
        }
        $ui.CatCombo.SelectedItem = $sel
        # Pri samo eni kategoriji filter nima smisla.
        $ui.CatCombo.Parent.Visibility = if ($counts.Count -gt 1) { 'Visible' } else { 'Collapsed' }
    } finally { $script:UpdatingCats = $false }
}

function Get-WFSelection {
    $sel = @{}
    foreach ($k in 'Apps', 'Tweaks', 'Debloat', 'Repairs') {
        $ids = New-Object System.Collections.Generic.List[string]
        foreach ($i in $script:Items[$k]) { if ($i.Selected) { $ids.Add($i.Id) } }
        $sel[$k] = $ids.ToArray()
    }
    $sel
}

function Update-WFSelCount {
    if ($script:BulkSelect) { return }
    $s = Get-WFSelection
    $ui = $script:UI
    $total = 0
    foreach ($k in $script:TabKinds) {
        $n = $s[$k].Count; $total += $n
        $ui["Count$k"].Text = [string]$n
        $ui["Badge$k"].Visibility = if ($n -gt 0) { 'Visible' } else { 'Collapsed' }
    }
    $ui.SelTotal.Text = [string]$total
    Update-WFSelectAllButton
}

function Set-WFStatuses {
    param($Result)
    foreach ($i in $script:Items.Tweaks) {
        $s = $Result.Tweaks[$i.Id]; if (-not $s) { continue }
        Set-WFItemStatus $i $s
        $i.Selectable = ($s -ne 'NotApplicable')
        if (-not $i.Selectable) { $i.Selected = $false }
    }
    $script:AppStatus = $Result.Apps
    $script:AppUpdates = $(if ($Result.ContainsKey('AppUpdates') -and $Result.AppUpdates) { $Result.AppUpdates } else { @{} })
    $script:ChocoMode = $Result.ChocoMode
    $script:AppsChecked = $true
    $missing = if ($script:Settings.source -eq 'choco') { 'NoChoco' } else { 'NoWinget' }
    foreach ($i in $script:Items.Apps) {
        $code = if ($null -eq $Result.Apps) { $missing } else { $Result.Apps[$i.Id] }
        Set-WFItemStatus $i $code
        $i.Selectable = ($code -notin 'NoWinget', 'NoChoco', 'NotInChoco', 'NotInWinget', 'WebOnly')
        if (-not $i.Selectable) { $i.Selected = $false }
    }
    Update-WFChocoBanner
    $script:DebloatStatus = $Result.Debloat
    foreach ($i in $script:Items.Debloat) { Set-WFItemStatus $i $Result.Debloat[$i.Id] }
    Update-WFStatusCounts
    # Stanja so nova - pogled s filtrom (npr. Nameščeno, Posodobitve) se mora ponovno izrisati.
    Update-WFViews
    if ($script:DetailItem) { Show-WFDetail $script:DetailItem }
}
#endregion

#region Tema, jezik, strani, pogledi
function Set-WFTheme {
    param([ValidateSet('dark', 'light')][string]$Theme)
    $res = $script:UI.Window.Resources
    $p = $script:Palettes[$Theme]
    foreach ($k in $p.Keys) {
        $b = New-Object Windows.Media.SolidColorBrush ([Windows.Media.ColorConverter]::ConvertFromString($p[$k]))
        $b.Freeze()
        # Cast odvije PSObject ovoj; brez njega WPF prejme PSObject in ga zavrne.
        $res[$k] = [Windows.Media.SolidColorBrush]$b
    }
    $script:Settings.theme = $Theme
    if ($script:Hwnd -ne [IntPtr]::Zero) { $script:NativeType::SetDarkTitleBar($script:Hwnd, ($Theme -eq 'dark')) }
}

function Set-WFUiLanguage {
    param([ValidateSet('sl', 'en')][string]$Lang)
    Set-WFLanguage $Lang
    $script:Settings.lang = $Lang
    $res = $script:UI.Window.Resources
    $strings = Get-WFUiStrings
    foreach ($k in $strings.Keys) { if ($k.StartsWith('ui.')) { $res[$k] = [string]$strings[$k] } }
    # Besedila elementov le, če so v drugem jeziku (ob zagonu so že izrisana v pravem).
    if ($script:ItemsLang -ne $Lang) {
        foreach ($kind in $script:TabKinds) { Update-WFItemTexts @($script:Items[$kind]) }
        $script:ItemsLang = $Lang
        foreach ($v in $script:Views.Values) { $v.Refresh() }
    }
    Update-WFPageHeader
    Update-WFFilterBar
    Update-WFSignature
    if ($script:DetailItem) { Show-WFDetail $script:DetailItem }
    if ($script:Page -eq 'History') { Update-WFHistory }
    Update-WFSystemView
    Update-WFLogText
}

function Update-WFSignature {
    <# Podpis avtorja v trenutnem jeziku (branding.json: {"sl": ..., "en": ...} ali navaden niz). #>
    $ui = $script:UI
    if (-not $script:Branding) { return }
    $sig = Get-WFText $script:Branding.signature
    $role = Get-WFText $script:Branding.role
    $ui.SignLine1.Text = $sig; $ui.SignLine2.Text = $role
    $ui.AboutSign1.Text = $sig; $ui.AboutSign2.Text = $role
}

function Update-WFPageHeader {
    $script:UI.PageTitle.Text = tr ("ui.nav.{0}" -f $script:Page.ToLower())
    $script:UI.PageSub.Text = tr ("ui.page.{0}.sub" -f $script:Page)
}

function Update-WFChocoBanner {
    $ui = $script:UI
    $show = ($script:Page -eq 'Apps' -and $script:Settings.source -eq 'choco' -and $script:AppsChecked -and $null -eq $script:AppStatus)
    $ui.ChocoBanner.Visibility = if ($show) { 'Visible' } else { 'Collapsed' }
    $enabled = $script:IsAdmin -and -not $script:CurrentJob
    $ui.BtnInstallChoco.IsEnabled = $enabled
    $ui.BtnPortableChoco.IsEnabled = $enabled
    # Način Chocolateyja pod izbiro vira (samo ko je izbran Chocolatey).
    $mode = $script:ChocoMode
    if ($script:Settings.source -eq 'choco' -and $mode) {
        $ui.ChocoModeText.SetResourceReference([Windows.Controls.TextBlock]::TextProperty, "ui.choco.mode.$mode")
        $ui.ChocoModeText.Visibility = 'Visible'
    } else {
        $ui.ChocoModeText.Visibility = 'Collapsed'
    }
}

function Set-WFSource {
    param([ValidateSet('winget', 'choco')][string]$Source)
    if ($script:Settings.source -eq $Source -and $script:AppsChecked) { return }
    $script:Settings.source = $Source
    $script:AppStatus = $null
    $script:AppUpdates = @{}
    $script:AppsChecked = $false
    # Ob zagonu so elementi že pripravljeni za ta vir - ponovni izris le ob dejanski menjavi.
    if ($script:ItemsSource -ne $Source) {
        foreach ($i in $script:Items.Apps) { $i.Meta = Get-WFItemMeta 'Apps' $script:CatalogById.Apps[$i.Id] }
        $script:ItemsSource = $Source
    }
    foreach ($i in $script:Items.Apps) { if ($i.StatusCode -ne 'Checking') { Set-WFItemStatus $i 'Checking' } }
    if ($script:Started) { Update-WFStatusCounts; Update-WFViews }
    Update-WFChocoBanner
    if ($script:DetailItem -and $script:DetailItem.Kind -eq 'Apps') { Show-WFDetail $script:DetailItem }
    if ($script:Started) { Start-WFRefresh }
}

function Set-WFView {
    param([ValidateSet('list', 'tiles')][string]$View)
    $script:Settings.view = $View
    if ($script:Page -in $script:SpecialPages) { return }
    $script:UI.ItemList.Visibility = if ($View -eq 'list') { 'Visible' } else { 'Collapsed' }
    $script:UI.TileScroll.Visibility = if ($View -eq 'tiles') { 'Visible' } else { 'Collapsed' }
}

function Set-WFPage {
    param([string]$Page)
    $ui = $script:UI
    $script:Page = $Page
    # Filtri se ob menjavi strani ponastavijo.
    $script:CategoryFilter = ''
    $script:StatusFilter = 'all'
    Update-WFPageHeader
    Clear-WFDetail
    Update-WFChocoBanner
    Update-WFFilterBar
    Update-WFViews
    if ($Page -in $script:SpecialPages) {
        $ui.ItemList.Visibility = 'Collapsed'; $ui.TileScroll.Visibility = 'Collapsed'
        $ui.HistoryPanel.Visibility = if ($Page -eq 'History') { 'Visible' } else { 'Collapsed' }
        $ui.SystemPanel.Visibility = if ($Page -eq 'System') { 'Visible' } else { 'Collapsed' }
        $ui.DetailPanel.Visibility = 'Collapsed'
        $ui.DetailCol.Width = New-Object Windows.GridLength 0
        $ui.Toolbar.Visibility = 'Hidden'
        if ($Page -eq 'History') { Update-WFHistory }
        elseif ($script:SysReport) { Update-WFSystemView }
        else { Start-WFSystemInfo }
        return
    }
    $ui.HistoryPanel.Visibility = 'Collapsed'
    $ui.SystemPanel.Visibility = 'Collapsed'
    $ui.Toolbar.Visibility = 'Visible'
    $view = $script:Views[$Page]
    $ui.ItemList.ItemsSource = $view
    $ui.TileList.ItemsSource = $view
    Set-WFView $script:Settings.view
}

function Update-WFHistory {
    $items = @(Get-WFBackup)
    $script:UI.HistoryList.ItemsSource = $items
    $script:UI.HistoryEmpty.Visibility = if ($items.Count -eq 0) { 'Visible' } else { 'Collapsed' }
}
#endregion

#region Stran Sistem
$script:SpecialPages = @('History', 'System')
$script:SysReport = $null
$script:SysPending = $false
$script:SysReveal = $false
$script:PublicIpPending = $false

function Start-WFSystemInfo {
    <# Zbere podatke o sistemu v ozadju (CIM poizvedbe trajajo nekaj sekund). #>
    if ($script:SysPending) { return }
    $script:SysPending = $true
    $ui = $script:UI
    $ui.SysLoading.Visibility = 'Visible'
    $ui.SysScroll.Visibility = 'Collapsed'
    $ui.BtnSysRefresh.IsEnabled = $false
    Start-WFJob -Detail -Work { Get-WFSystemReport } -OnDone {
        param($res)
        $script:SysPending = $false
        $r = @($res | Where-Object { $null -ne $_ -and $_.PSObject.Properties['Sections'] }) | Select-Object -Last 1
        if ($r) { $script:SysReport = $r; Write-WFUiLog (tr 'log.sys.done') 'Ok' }
        $script:UI.BtnSysRefresh.IsEnabled = $true
        Update-WFSystemView
    }
}

function Update-WFSystemView {
    <# Izriše kartice v trenutnem jeziku (oznake in vrednosti so ključi prevodov). #>
    $ui = $script:UI
    $r = $script:SysReport
    if (-not $ui -or -not $ui.SysList) { return }
    $ui.SysLoading.Visibility = if ($script:SysPending) { 'Visible' } else { 'Collapsed' }
    $ui.SysScroll.Visibility = if ($script:SysPending) { 'Collapsed' } else { 'Visible' }
    $ui.BtnSysCopy.IsEnabled = [bool]$r; $ui.BtnSysSave.IsEnabled = [bool]$r; $ui.BtnSysPublicIp.IsEnabled = [bool]$r -and -not $script:PublicIpPending
    if (-not $r) { $ui.SysStamp.Text = ''; return }
    $hasSecret = $false
    $cards = foreach ($s in $r.Sections) {
        $rows = foreach ($row in $s.Rows) {
            if ($row.Secret) { $hasSecret = $true }
            [pscustomobject]@{ Key = Get-WFInfoLabel $row; Value = Get-WFInfoValueText $row -RevealSecrets:$script:SysReveal; Mono = $row.Mono; Tone = $row.Tone }
        }
        [pscustomobject]@{ Title = tr $s.Title; Icon = [string][char]$s.Icon; Rows = @($rows) }
    }
    $ui.SysList.ItemsSource = @($cards)
    $ui.SysStamp.Text = '{0}  ·  {1}' -f (tr 'sys.report.title' $r.Computer), $r.Created.ToString('yyyy-MM-dd HH:mm')
    $ui.BtnSysReveal.Visibility = if ($hasSecret) { 'Visible' } else { 'Collapsed' }
    $ui.SysRevealText.SetResourceReference([Windows.Controls.TextBlock]::TextProperty, $(if ($script:SysReveal) { 'ui.sys.hide' } else { 'ui.sys.reveal' }))
    $ui.SysRevealIcon.Text = [string][char]$(if ($script:SysReveal) { 0xED1A } else { 0xE7B3 })
}

function Start-WFPublicIp {
    <# Javni IP le na izrecen klik (zahteva na api.ipify.org); rezultat se doda v kartico Omrežje. #>
    if (-not $script:SysReport -or $script:PublicIpPending) { return }
    $script:PublicIpPending = $true
    $script:UI.BtnSysPublicIp.IsEnabled = $false
    Start-WFJob -Detail -Work { Get-WFPublicIp } -OnDone {
        param($res)
        $script:PublicIpPending = $false
        $script:UI.BtnSysPublicIp.IsEnabled = $true
        $ip = @($res | Where-Object { $_ -is [hashtable] }) | Select-Object -Last 1
        if (-not $ip -or (-not $ip.V4 -and -not $ip.V6)) { Write-WFUiLog (tr 'log.sys.publicIpFail') 'Warn'; return }
        $r = $script:SysReport
        $net = @($r.Sections | Where-Object { $_.Id -eq 'network' })[0]
        $new = @()
        if ($ip.V4) { $new += [pscustomobject]@{ Label = 'sys.publicIp'; Value = $ip.V4; Mono = $true; Tone = ''; Secret = $false } }
        if ($ip.V6) { $new += [pscustomobject]@{ Label = 'sys.publicIp6'; Value = $ip.V6; Mono = $true; Tone = ''; Secret = $false } }
        if ($net) {
            $net.Rows = @($new) + @($net.Rows | Where-Object { $_.Label -notin 'sys.publicIp', 'sys.publicIp6' })
        } else {
            $r.Sections = @($r.Sections) + [pscustomobject]@{ Id = 'network'; Title = 'sys.sec.network'; Icon = 0xE839; Rows = @($new) }
        }
        Write-WFUiLog (tr 'log.sys.publicIp' ((@($ip.V4, $ip.V6) | Where-Object { $_ }) -join ' · ')) 'Ok'
        Update-WFSystemView
    }
}

function Save-WFSystemReport {
    $r = $script:SysReport
    if (-not $r) { return }
    $dlg = New-Object Microsoft.Win32.SaveFileDialog
    $dlg.Filter = 'HTML (*.html)|*.html|Text (*.txt)|*.txt'
    $dlg.FileName = 'WinForge-{0}-{1}' -f $r.Computer, $r.Created.ToString('yyyyMMdd-HHmm')
    $dlg.InitialDirectory = [Environment]::GetFolderPath('Desktop')
    if (-not $dlg.ShowDialog($script:UI.Window)) { return }
    $as = if ($dlg.FileName -match '\.txt$') { 'Text' } else { 'Html' }
    $content = Format-WFSystemReport -Report $r -As $as -RevealSecrets:$script:SysReveal
    [IO.File]::WriteAllText($dlg.FileName, $content, (New-Object Text.UTF8Encoding($true)))
    Write-WFUiLog (tr 'log.sys.saved' $dlg.FileName) 'Ok'
}
#endregion

#region Panel s podrobnostmi
function New-WFRow {
    param([string]$Key, $Value, [bool]$Mono = $false, [string]$Tone = '')
    [pscustomobject]@{ Key = $Key; Value = [string]$Value; Mono = $Mono; Tone = $Tone }
}

function Set-WFDetailVisible {
    <# Panel s podrobnostmi zaseda prostor samo, ko je izbran element - sicer ima seznam vso širino. #>
    param([bool]$Visible)
    $ui = $script:UI
    if ($script:Page -in $script:SpecialPages) { $Visible = $false }
    $ui.DetailPanel.Visibility = if ($Visible) { 'Visible' } else { 'Collapsed' }
    $ui.DetailCol.Width = New-Object Windows.GridLength $(if ($Visible) { $script:DetailWidth } else { 0 })
}

function Open-WFPanel {
    <# Odpre klasično nadzorno ploščo/konzolo. Cilj je vedno iz kataloga (repairs.json, polje "open"). #>
    param([string]$Target)
    if (-not $Target) { return }
    $known = @(Get-WFCatalog -Kind Repairs | ForEach-Object { Get-WFProp $_ 'open' '' } | Where-Object { $_ })
    if ($known -notcontains $Target) { return }
    try { Start-Process $Target -ErrorAction Stop } catch { Write-WFUiLog $_.Exception.Message 'Error' }
}

function Clear-WFDetail {
    $script:DetailItem = $null
    $script:UI.DetailBody.Visibility = 'Collapsed'
    $script:UI.DetailEmpty.Visibility = 'Visible'
    if ($script:UI.ItemList.SelectedItem) { $script:UI.ItemList.SelectedItem = $null }
    Set-WFDetailVisible $false
}

function Show-WFDetail {
    param($Item)
    $ui = $script:UI
    $script:DetailItem = $Item
    Set-WFDetailVisible $true
    if ($ui.DetailScroll) { $ui.DetailScroll.ScrollToTop() }
    $ui.DetailEmpty.Visibility = 'Collapsed'
    $ui.DetailBody.Visibility = 'Visible'
    $ui.DetailBody.DataContext = $Item
    $ui.DetailTitle.Text = $Item.Name
    $ui.DetailSub.Text = '{0}  ·  {1}' -f (tr "kind.$($script:KindSingular[$Item.Kind])"), $Item.Category
    $ui.DetailDesc.Text = $Item.Description
    $ui.BtnVerify.Visibility = 'Collapsed'
    $ui.BtnHomepage.Visibility = 'Collapsed'
    $ui.BtnOpenPanel.Visibility = 'Collapsed'
    $ui.DetailNote.Visibility = 'Collapsed'
    $loading = $false
    $rows = New-Object System.Collections.ArrayList
    $entry = $script:CatalogById[$Item.Kind][$Item.Id]

    switch ($Item.Kind) {
        'Tweaks' {
            foreach ($d in Get-WFTweakDetail -Id $Item.Id) {
                $tone = if ($d.Applied -eq $true) { 'good' } else { '' }
                $val = "{0}`n-> {1}   ({2}: {3})" -f $d.Target, $d.Desired, (tr 'fmt.now'), $d.Current
                [void]$rows.Add((New-WFRow (tr "act.$($d.Type)") $val $true $tone))
            }
            $min = Get-WFProp $entry 'minBuild'
            if ($min) { [void]$rows.Add((New-WFRow 'Windows build' ">= $min" $true)) }
        }
        'Apps' {
          if (Test-WFWebOnly $entry) {
            [void]$rows.Add((New-WFRow (tr 'dk.publisher') (Get-WFProp $entry 'publisher' '')))
            [void]$rows.Add((New-WFRow (tr 'dk.homepage') $entry.homepage $true))
            $ui.DetailNote.Text = tr 'dk.webOnlyNote'
            $ui.DetailNote.Visibility = 'Visible'
            $script:HomepageUrl = $entry.homepage; $ui.BtnHomepage.Visibility = 'Visible'
            break
          }          # Nameščena in razpoložljiva različica (posodobitev)
          $upd = $script:AppUpdates[$Item.Id]
          if ($upd) {
            [void]$rows.Add((New-WFRow (tr 'dk.installedVersion') $upd.Current $true))
            [void]$rows.Add((New-WFRow (tr 'dk.availableVersion') $upd.Available $true 'warn'))
          }
          if ($script:Settings.source -eq 'choco') {
            $loading = Add-WFChocoRows $Item $entry $rows
          } elseif (-not (Get-WFPackageId $entry 'winget')) {
            [void]$rows.Add((New-WFRow 'winget' (tr 'st.NotInWinget') $false 'warn'))
          } else {
            $wid = Get-WFPackageId $entry 'winget'
            [void]$rows.Add((New-WFRow (tr 'dk.wingetId') $wid $true))
            $info = $script:WingetCache[$wid]
            if ($null -eq $info) {
                [void]$rows.Add((New-WFRow (tr 'dk.publisher') (Get-WFProp $entry 'publisher' '')))
                if ($null -ne $script:AppStatus) { $loading = $true; Start-WFDetailFetch 'winget' $wid $Item.Id }
            } elseif (-not $info.Found) {
                [void]$rows.Add((New-WFRow (tr 'dk.publisher') (Get-WFProp $entry 'publisher' '')))
                [void]$rows.Add((New-WFRow 'winget' (tr 'dk.wingetNotFound') $false 'warn'))
            } else {
                foreach ($pair in @(
                        @('dk.publisher', $info.Publisher, $false), @('dk.version', $info.Version, $false), @('dk.license', $info.License, $false),
                        @('dk.publisherUrl', $info.PublisherUrl, $true), @('dk.homepage', $info.Homepage, $true), @('dk.releaseDate', $info.ReleaseDate, $false),
                        @('dk.installerType', $info.InstallerType, $false), @('dk.installerUrl', $info.InstallerUrl, $true), @('dk.sha256', $info.InstallerSha256, $true))) {
                    if ($pair[1]) { [void]$rows.Add((New-WFRow (tr $pair[0]) $pair[1] $pair[2])) }
                }
                $ui.DetailNote.Text = tr 'dk.verifyNote'
                $ui.DetailNote.Visibility = 'Visible'
                $hp = if ($info.Homepage) { $info.Homepage } else { $info.PublisherUrl }
                if ($hp -match '^https?://') { $script:HomepageUrl = $hp; $ui.BtnHomepage.Visibility = 'Visible' }
            }
            $v = $script:VerifyCache[$wid]
            if ($v) {
                [void]$rows.Add((New-WFRow (tr 'dk.file') ('{0} ({1} MB)' -f $v.File, $v.SizeMB)))
                [void]$rows.Add((New-WFRow (tr 'dk.dlSha256') $v.Sha256 $true))
                if ($v.HashMatch) { [void]$rows.Add((New-WFRow (tr 'dk.hashMatch') (tr 'dk.match') $false 'good')) }
                else { [void]$rows.Add((New-WFRow (tr 'dk.hashMatch') ('{0}  (manifest: {1})' -f (tr 'dk.mismatch'), $v.ExpectedSha256) $false 'bad')) }
                switch ($v.SignatureStatus) {
                    'Valid'     { [void]$rows.Add((New-WFRow (tr 'dk.signature') 'Valid ✔' $false 'good')) }
                    'NotSigned' { [void]$rows.Add((New-WFRow (tr 'dk.signature') (tr 'dk.notSigned') $false 'warn')) }
                    default     { [void]$rows.Add((New-WFRow (tr 'dk.signature') $v.SignatureStatus $false 'bad')) }
                }
                if ($v.Signer) {
                    [void]$rows.Add((New-WFRow (tr 'dk.signer') $v.Signer $false $(if ($v.SignatureStatus -eq 'Valid') { 'good' } else { '' })))
                    [void]$rows.Add((New-WFRow (tr 'dk.issuer') $v.Issuer))
                    [void]$rows.Add((New-WFRow (tr 'dk.thumbprint') $v.Thumbprint $true))
                    $expired = $v.ValidTo -and ([datetime]$v.ValidTo -lt (Get-Date))
                    if ($expired -and $v.TimeStamper -and $v.SignatureStatus -eq 'Valid') { [void]$rows.Add((New-WFRow (tr 'dk.validTo') (tr 'dk.expiredTs' $v.ValidTo) $false 'warn')) }
                    else { [void]$rows.Add((New-WFRow (tr 'dk.validTo') $v.ValidTo $false $(if ($expired) { 'bad' } else { '' }))) }
                }
                if ($v.TimeStamper) { [void]$rows.Add((New-WFRow (tr 'dk.timestamp') $v.TimeStamper)) }
            } elseif ($null -ne $script:AppStatus) {
                $ui.BtnVerify.Visibility = 'Visible'
                $ui.BtnVerify.IsEnabled = -not $script:DetailPending.ContainsKey("verify:$wid")
                if ($script:DetailPending.ContainsKey("verify:$wid")) { $loading = $true }
            }
          }
        }
        'Debloat' {
            [void]$rows.Add((New-WFRow (tr 'dk.package') $Item.Id $true))
            $d = $script:AppxCache[$Item.Id]
            if ($null -eq $d) { $loading = $true; Start-WFDetailFetch 'appx' $Item.Id }
            elseif (-not $d.Installed) { [void]$rows.Add((New-WFRow (tr 'dk.signature') (tr 'dk.appxMissing'))) }
            else {
                [void]$rows.Add((New-WFRow (tr 'dk.publisher') $d.Publisher $true))
                [void]$rows.Add((New-WFRow (tr 'dk.version') $d.Version))
                [void]$rows.Add((New-WFRow (tr 'dk.signatureKind') $d.SignatureKind $false $(if ($d.SignatureKind -in 'System', 'Store') { 'good' } else { 'warn' })))
                [void]$rows.Add((New-WFRow (tr 'dk.nonRemovable') $(if ($d.NonRemovable) { tr 'dk.yes' } else { tr 'dk.no' }) $false $(if ($d.NonRemovable) { 'bad' } else { '' })))
                [void]$rows.Add((New-WFRow (tr 'dk.location') $d.InstallLocation $true))
            }
        }
        'Repairs' {
            [void]$rows.Add((New-WFRow (tr 'dk.command') (Get-WFProp $entry 'command' '') $true))
            if (Get-WFProp $entry 'open' '') { $script:OpenTarget = $entry.open; $ui.BtnOpenPanel.Visibility = 'Visible' }
        }
    }
    $ui.DetailRows.ItemsSource = $rows.ToArray()
    $ui.DetailLoading.Visibility = if ($loading) { 'Visible' } else { 'Collapsed' }
}

function Add-WFChocoRows {
    <# Vrstice podrobnosti za Chocolatey paket; vrne $true, če se podatki še nalagajo. #>
    param($Item, $Entry, [System.Collections.ArrayList]$Rows)
    $ui = $script:UI
    $cid = Get-WFPackageId $Entry 'choco'
    if (-not $cid) {
        [void]$Rows.Add((New-WFRow 'Chocolatey' (tr 'st.NotInChoco') $false 'warn'))
        return $false
    }
    [void]$Rows.Add((New-WFRow (tr 'dk.chocoId') $cid $true))
    $info = $script:ChocoCache[$cid]
    if ($null -eq $info) {
        [void]$Rows.Add((New-WFRow (tr 'dk.publisher') (Get-WFProp $Entry 'publisher' '')))
        Start-WFDetailFetch 'choco' $cid $Item.Id
        return $true
    }
    if (-not $info.Found) {
        [void]$Rows.Add((New-WFRow 'Chocolatey' (tr 'dk.chocoNotFound') $false 'warn'))
        return $false
    }
    # "Exempted" = moderator je paket izvzel iz avtomatskega preverjanja (npr. velike namestitve) - ni napaka.
    $toneOf = { param($v, [string[]]$good) if (-not $v -or $v -eq 'Exempted') { '' } elseif ($good -contains $v) { 'good' } else { 'bad' } }
    $moderation = if ($info.ApprovedDate) { '{0} ({1})' -f $info.Status, $info.ApprovedDate } else { $info.Status }
    $modTone = if ($info.Status -eq 'Approved') { 'good' } elseif ($info.Status) { 'warn' } else { '' }
    foreach ($r in @(
            @('dk.authors', $info.Authors, $false, ''),
            @('dk.version', $info.Version, $false, ''),
            @('dk.published', $info.Published, $false, ''),
            @('dk.moderation', $moderation, $false, $modTone),
            @('dk.testing', $info.TestStatus, $false, (& $toneOf $info.TestStatus @('Passing'))),
            @('dk.validation', $info.ValidationStatus, $false, (& $toneOf $info.ValidationStatus @('Passing'))),
            @('dk.virusScan', $info.ScanStatus, $false, (& $toneOf $info.ScanStatus @('NotFlagged', 'Exempted'))),
            # FindPackagesById pogosto vrne DownloadCount=0 (ni izpolnjen) - takrat ga ne prikažemo, da ne zavaja.
            @('dk.downloads', $(if ($info.Downloads -and [int64]$info.Downloads -gt 0) { '{0:N0}' -f [int64]$info.Downloads } else { '' }), $false, ''),
            @('dk.homepage', $info.ProjectUrl, $true, ''),
            @('dk.packageUrl', $info.GalleryUrl, $true, ''),
            @('dk.packageSource', $info.PackageSourceUrl, $true, ''),
            @('dk.checksum', $(if ($info.Hash) { '{0}: {1}' -f $info.HashAlgorithm, $info.Hash } else { '' }), $true, ''))) {
        if ($r[1]) { [void]$Rows.Add((New-WFRow (tr $r[0]) $r[1] $r[2] $r[3])) }
    }
    $ui.DetailNote.Text = tr 'dk.chocoNote'
    $ui.DetailNote.Visibility = 'Visible'
    $hp = if ($info.ProjectUrl) { $info.ProjectUrl } else { $info.GalleryUrl }
    if ($hp -match '^https?://') { $script:HomepageUrl = $hp; $ui.BtnHomepage.Visibility = 'Visible' }
    $false
}

function Start-WFDetailFetch {
    param([string]$Type, [string]$Id, [string]$ItemId = $Id)
    $key = "${Type}:$Id"
    if ($script:DetailPending.ContainsKey($key)) { return }
    $script:DetailPending[$key] = $true
    $work = switch ($Type) {
        'winget' { { Get-WFWingetInfo -Id $p.Id } }
        'choco'  { { Get-WFChocoInfo -Id $p.Id } }
        'appx'   { { Get-WFAppxDetail -Name $p.Id } }
        'verify' { { Test-WFWingetInstaller -Id $p.Id } }
    }
    Start-WFJob -Detail -Work $work -Params @{ Id = $Id } -Context @{ Type = $Type; Id = $Id; ItemId = $ItemId; Key = $key } -OnDone {
        param($res, $ctx)
        $script:DetailPending.Remove($ctx.Key)
        $obj = @($res | Where-Object { $null -ne $_ -and $_ -isnot [string] -and $_ -isnot [hashtable] }) | Select-Object -Last 1
        switch ($ctx.Type) {
            'winget' { $script:WingetCache[$ctx.Id] = $(if ($obj) { $obj } else { [pscustomobject]@{ Found = $false } }) }
            'choco'  { $script:ChocoCache[$ctx.Id] = $(if ($obj) { $obj } else { [pscustomobject]@{ Found = $false } }) }
            'appx'   { $script:AppxCache[$ctx.Id] = $(if ($obj) { $obj } else { [pscustomobject]@{ Installed = $false } }) }
            'verify' { if ($obj) { $script:VerifyCache[$ctx.Id] = $obj } }
        }
        if ($script:DetailItem -and $script:DetailItem.Id -eq $ctx.ItemId) { Show-WFDetail $script:DetailItem }
    }
}
#endregion

#region Asinhrono izvajanje (ločeni runspace-i, da GUI ne zmrzne)
function Start-WFJob {
    param(
        [Parameter(Mandatory)][scriptblock]$Work, [hashtable]$Params = @{}, [scriptblock]$OnDone,
        [string]$BusyText = '', [hashtable]$Context = @{}, [switch]$Detail
    )
    if (-not $Detail -and $script:CurrentJob) { Write-WFUiLog (tr 'log.wait'); return }
    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = 'STA'
    $rs.ThreadOptions = 'ReuseThread'
    $rs.Open()
    $rs.SessionStateProxy.SetVariable('WFLogQueue', $script:LogQueue)
    $psd1 = (Join-Path $script:ModuleRoot 'WinForge.psd1').Replace("'", "''")
    $code = "param(`$p)`r`nImport-Module '$psd1' -Force -DisableNameChecking`r`nSet-WFLanguage '$(Get-WFLanguage)'`r`n" + $Work.ToString()
    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    [void]$ps.AddScript($code).AddArgument($Params)
    $job = @{ PS = $ps; Runspace = $rs; Handle = $ps.BeginInvoke(); OnDone = $OnDone; Context = $Context }
    if ($Detail) { [void]$script:DetailJobs.Add($job) }
    else { $script:CurrentJob = $job; Set-WFBusy $true $BusyText }
}

function Complete-WFJob {
    param($Job)
    $result = $null
    try {
        $result = @($Job.PS.EndInvoke($Job.Handle) | ForEach-Object { $_ })
    } catch {
        $msg = if ($_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message }
        Write-WFUiLog $msg 'Error'
    }
    foreach ($e in $Job.PS.Streams.Error) { Write-WFUiLog "$e" 'Error' }
    $Job.PS.Dispose(); $Job.Runspace.Dispose()
    , $result
}

function Invoke-WFTimerTick {
    Add-WFLogEntries

    foreach ($job in @($script:DetailJobs)) {
        if (-not $job.Handle.IsCompleted) { continue }
        $script:DetailJobs.Remove($job)
        $res = Complete-WFJob $job
        if ($job.OnDone) { try { & $job.OnDone $res $job.Context } catch { Write-WFUiLog $_.Exception.Message 'Error' } }
    }

    $job = $script:CurrentJob
    if ($null -eq $job -or -not $job.Handle.IsCompleted) { return }
    $script:CurrentJob = $null
    $res = Complete-WFJob $job
    Set-WFBusy $false
    if ($job.OnDone) { try { & $job.OnDone $res $job.Context } catch { Write-WFUiLog $_.Exception.Message 'Error' } }
}

function Set-WFBusy {
    param([bool]$Busy, [string]$Text = '')
    $ui = $script:UI
    foreach ($b in 'BtnApply', 'BtnPlan', 'BtnRefresh', 'BtnUndo', 'BtnLoad', 'SrcWinget', 'SrcChoco', 'BtnInstallChoco', 'BtnPortableChoco') { $ui[$b].IsEnabled = -not $Busy }
    if (-not $script:IsAdmin) { foreach ($b in 'BtnApply', 'BtnUndo', 'BtnInstallChoco', 'BtnPortableChoco') { $ui[$b].IsEnabled = $false } }
    $ui.BusyBar.Visibility = if ($Busy) { 'Visible' } else { 'Collapsed' }
    $ui.StatusText.Text = $Text
}

$script:JobScripts = @{
    Refresh = {
        Write-WFLog (Get-WFString 'log.checking') Step
        $r = @{ Tweaks = @{}; Apps = $null; Debloat = @{}; ChocoMode = (Get-WFChocoMode) }
        foreach ($s in Get-WFTweakStatus) { $r.Tweaks[$s.Id] = $s.Status }
        $r.Debloat = Get-WFDebloatStatus
        Write-WFLog (Get-WFString 'log.checkingApps' $(if ($p.PackageManager -eq 'choco') { 'Chocolatey' } else { 'winget' }))
        $pmName = $(if ($p.PackageManager -eq 'choco') { 'Chocolatey' } else { 'winget' })
        Write-WFLog (Get-WFString 'log.checkingUpdates' $pmName)
        $r.AppUpdates = Get-WFAppUpdates -PackageManager $p.PackageManager
        $r.Apps = Get-WFAppStatus -PackageManager $p.PackageManager -Updates $r.AppUpdates
        if ($r.Apps) { Write-WFLog (Get-WFString 'log.updatesFound' $r.AppUpdates.Count) }
        Write-WFLog (Get-WFString 'log.refreshed') Ok
        $r
    }
    Plan = {
        Get-WFPlan -Tweaks $p.Tweaks -Apps $p.Apps -Debloat $p.Debloat -Repairs $p.Repairs -AppStatus $p.AppStatus -DebloatStatus $p.DebloatStatus -AppUpdates $p.AppUpdates -PackageManager $p.PackageManager |
            Select-Object Kind, Id, Name, NameRef, Change, ChangeRef
    }
    Apply = {
        Invoke-WFApply -Tweaks $p.Tweaks -Apps $p.Apps -Debloat $p.Debloat -Repairs $p.Repairs `
            -AppStatus $p.AppStatus -DebloatStatus $p.DebloatStatus -AppUpdates $p.AppUpdates -PackageManager $p.PackageManager -NoRestorePoint:(-not $p.RestorePoint) -Confirm:$false
    }
    Undo = { Restore-WFBackup -Id $p.Id -Confirm:$false }
    InstallChoco = { Install-WFChocolatey }
    PortableChoco = { Install-WFChocolateyPortable }
}

function Start-WFRefresh {
    Start-WFJob -Work $script:JobScripts.Refresh -Params @{ PackageManager = $script:Settings.source } -BusyText (tr 'log.checking') -OnDone {
        param($res)
        $r = $res | Where-Object { $_ -is [hashtable] } | Select-Object -Last 1
        if ($r) { Set-WFStatuses $r }
    }
}

function Get-WFJobParams {
    $p = Get-WFSelection
    $p.AppStatus = $script:AppStatus
    $p.DebloatStatus = $script:DebloatStatus
    $p.RestorePoint = [bool]$script:UI.ChkRestorePoint.IsChecked
    $p.PackageManager = $script:Settings.source
    $p.AppUpdates = $script:AppUpdates
    $p
}

function Format-WFPlanText {
    param($Plan, [int]$Max = 0)
    $lines = @(foreach ($x in $Plan) { '- [{0}] {1}: {2}' -f (tr "kind.$($x.Kind)"), $x.Name, $x.Change })
    if ($Max -gt 0 -and $lines.Count -gt $Max) { $lines = @($lines | Select-Object -First $Max) + (tr 'msg.more' ($Plan.Count - $Max)) }
    $lines -join "`n"
}

function Get-WFPlanResult {
    # Vejica: tudi seznam z eno samo spremembo ostane seznam (sicer ga PowerShell razpakira in .Count v strogem načinu ne obstaja).
    param($Res)
    , @($Res | Where-Object { $_ -and $_.PSObject.Properties['Change'] })
}
#endregion

function Show-WinForge {
    <#
    .SYNOPSIS
    Odpre grafični vmesnik WinForge.
    #>
    [CmdletBinding()]
    param()
    if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') { throw (tr 'err.sta') }
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
    Initialize-WFItemType

    $xamlText = Get-Content (Join-Path $script:ModuleRoot 'Gui\MainWindow.xaml') -Raw -Encoding UTF8
    $win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml]$xamlText)))

    $ui = @{ Window = $win }
    $names = @('LangSl', 'LangEn', 'ThemeDark', 'ThemeLight', 'AdminBadge', 'AdminIcon', 'AdminText', 'SysInfo',
        'NavApps', 'NavTweaks', 'NavDebloat', 'NavRepairs', 'NavHistory', 'NavSystem', 'SystemPanel', 'SysStamp', 'SysLoading', 'SysScroll', 'SysList', 'BtnSysReveal', 'SysRevealIcon', 'SysRevealText', 'BtnSysCopy', 'BtnSysSave', 'BtnSysPublicIp', 'BtnSysRefresh', 'PageTitle', 'PageSub', 'Toolbar', 'SearchBox',
        'ViewList', 'ViewTiles', 'BtnRecommended', 'BtnClear', 'BtnRefresh', 'ItemList', 'TileScroll', 'TileList',
        'HistoryPanel', 'HistoryList', 'HistoryEmpty','BtnOpenData', 'BtnUndo', 'DetailPanel', 'DetailEmpty', 'DetailBody', 'DetailTitle',
        'DetailSub', 'DetailDesc', 'DetailRows', 'DetailLoading', 'DetailNote', 'BtnVerify', 'BtnHomepage',
        'LogBox', 'BtnLogToggle', 'SelTotal', 'ChkRestorePoint', 'StatusText', 'BusyBar', 'BtnLoad', 'BtnSave', 'BtnPlan', 'BtnApply',
        'SrcWinget', 'SrcChoco', 'ChocoBanner', 'BtnInstallChoco', 'BtnPortableChoco', 'ChocoModeText', 'DetailCol',
        'FilterBar', 'StatusCombo', 'CatCombo',
        'BtnDetailClose', 'DetailScroll', 'BtnOpenPanel', 'LogHeader', 'LogLastLine','ViewListText', 'ViewTilesText', 'RecText', 'RecIcon', 'ClearText', 'LoadText', 'SaveText',
        'SignatureCard', 'SignLine1', 'SignLine2', 'AboutOverlay', 'AboutVersion', 'AboutSign1', 'AboutSign2', 'AboutCopyright', 'AboutSystem', 'BtnAboutClose')
    foreach ($k in $script:TabKinds) { $names += "Count$k", "Badge$k" }
    foreach ($n in $names) { $ui[$n] = $win.FindName($n) }
    # Ikona WinForge (namesto PowerShellove) v naslovni in opravilni vrstici
    try {
        $script:NativeType::SetAppId('Kosednar.WinForge')
        $ico = Join-Path $script:ModuleRoot 'Gui\winforge.ico'
        if (Test-Path $ico) { $win.Icon = [Windows.Media.Imaging.BitmapFrame]::Create((New-Object Uri $ico)) }
    } catch { }
    # Pogled z gumbi: skupine v "masonry" stolpcih (tip je dinamičen, zato ga nastavimo v kodi).
    $ui.TileList.GroupStyle[0].Panel = New-Object Windows.Controls.ItemsPanelTemplate (New-Object Windows.FrameworkElementFactory $script:GroupMasonryType)
    $ui.TileList.ItemsPanel = New-Object Windows.Controls.ItemsPanelTemplate (New-Object Windows.FrameworkElementFactory $script:TileGridType)
    $ui.SysList.ItemsPanel = New-Object Windows.Controls.ItemsPanelTemplate (New-Object Windows.FrameworkElementFactory $script:WideMasonryType)

    $script:UI = $ui
    $script:LogQueue = New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'
    $script:LogEntries = New-Object 'System.Collections.Generic.List[object]'
    $global:WFLogQueue = $script:LogQueue
    $script:CurrentJob = $null
    $script:DetailJobs = New-Object System.Collections.ArrayList
    $script:DetailPending = @{}
    $script:WingetCache = @{}; $script:VerifyCache = @{}; $script:AppxCache = @{}; $script:ChocoCache = @{}
    $script:AppsChecked = $false
    $script:Started = $false
    $script:AppUpdates = @{}
    $script:StatusFilter = 'all'
    $script:CategoryFilter = ''
    $script:UpdatingCats = $false
    $script:DetailWidth = 360
    $script:ChocoMode = $null
    $script:DetailItem = $null
    $script:HomepageUrl = $null
    $script:OpenTarget = $null
    $script:FilterText = ''
    $script:AppStatus = $null
    $script:DebloatStatus = $null
    $script:IsAdmin = Test-WFAdmin
    $script:Settings = Get-WFSettings
    $script:Hwnd = [IntPtr]::Zero
    $script:Page = 'Apps'
    $script:CatalogById = @{}

    Set-WFLanguage $script:Settings.lang
    $script:Items = @{}
    $script:Views = @{}
    $script:FilterPredicate = [Predicate[object]] { param($o) Test-WFFilter $o }
    foreach ($k in $script:TabKinds) {
        $col = New-WFGuiItems $k
        $script:Items[$k] = $col
        $view = [Windows.Data.CollectionViewSource]::GetDefaultView($col)
        $view.GroupDescriptions.Add((New-Object Windows.Data.PropertyGroupDescription 'Category'))
        $script:Views[$k] = $view   # filter se doda šele, ko je potreben (Update-WFViews)
    }
    $script:ItemsLang = Get-WFLanguage
    $script:ItemsSource = $script:Settings.source
    # Število izbranih: en dogodek ob spremembi izbire (namesto obravnave na vsakem elementu).
    $script:SelHandler = [EventHandler] { Update-WFSelCount }
    $script:ItemType::add_SelectedChanged($script:SelHandler)

    # Podpis avtorja (branding.json)
    $script:Branding = Get-WFBranding
    Update-WFSignature
    $ui.AboutCopyright.Text = '© {0} {1}' -f $script:Branding.year, $script:Branding.author
    if (-not $script:Branding.signature) { $ui.SignatureCard.Visibility = 'Collapsed' }

    # Sistem / skrbnik
    $ui.SysInfo.Text ='Windows build {0}  ·  PowerShell {1}  ·  {2}' -f (Get-WFOSBuild), $PSVersionTable.PSVersion.ToString(2), $env:USERNAME
    if ($script:IsAdmin) {
        $ui.AdminText.SetResourceReference([Windows.Controls.TextBlock]::TextProperty, 'ui.admin')
    } else {
        $ui.AdminBadge.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'B.WarnSoft')
        $ui.AdminText.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'B.Warn')
        $ui.AdminIcon.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'B.Warn')
        $ui.AdminText.SetResourceReference([Windows.Controls.TextBlock]::TextProperty, 'ui.notAdmin')
    }

    #region Dogodki
    $ui.NavApps.Add_Checked({ Set-WFPage 'Apps' })
    $ui.NavTweaks.Add_Checked({ Set-WFPage 'Tweaks' })
    $ui.NavDebloat.Add_Checked({ Set-WFPage 'Debloat' })
    $ui.NavRepairs.Add_Checked({ Set-WFPage 'Repairs' })
    $ui.NavHistory.Add_Checked({ Set-WFPage 'History' })
    $ui.NavSystem.Add_Checked({ Set-WFPage 'System' })
    $ui.BtnSysRefresh.Add_Click({ Start-WFSystemInfo })
    $ui.BtnSysReveal.Add_Click({ $script:SysReveal = -not $script:SysReveal; Update-WFSystemView })
    $ui.BtnSysCopy.Add_Click({
        if (-not $script:SysReport) { return }
        [Windows.Clipboard]::SetText((Format-WFSystemReport -Report $script:SysReport -RevealSecrets:$script:SysReveal))
        Write-WFUiLog (tr 'log.sys.copied') 'Ok'
    })
    $ui.BtnSysSave.Add_Click({ Save-WFSystemReport })
    $ui.BtnSysPublicIp.Add_Click({ Start-WFPublicIp })
    $ui.LangSl.Add_Checked({ Set-WFUiLanguage 'sl' })
    $ui.LangEn.Add_Checked({ Set-WFUiLanguage 'en' })
    $ui.ThemeDark.Add_Checked({ Set-WFTheme 'dark' })
    $ui.ThemeLight.Add_Checked({ Set-WFTheme 'light' })
    # O programu
    $ui.SignatureCard.Add_MouseLeftButtonUp({
        $u = $script:UI
        $u.AboutVersion.Text = tr 'ui.about.version' $script:Branding.version
        $u.AboutSystem.Text = 'Windows build {0}  ·  PowerShell {1}  ·  {2}' -f (Get-WFOSBuild), $PSVersionTable.PSVersion.ToString(2), (Get-WFDataPath)
        $u.AboutOverlay.Visibility = 'Visible'
    })
    $ui.BtnAboutClose.Add_Click({ $script:UI.AboutOverlay.Visibility = 'Collapsed' })
    $ui.AboutOverlay.Add_MouseLeftButtonUp({
        param($s, $e)
        if ($e.OriginalSource -eq $s) { $s.Visibility = 'Collapsed' }   # klik na temno ozadje zapre
    })
    $win.Add_KeyDown({
        param($s, $e)
        if ($e.Key -eq 'Escape' -and $script:UI.AboutOverlay.Visibility -eq 'Visible') { $script:UI.AboutOverlay.Visibility = 'Collapsed' }
    })

    $ui.StatusCombo.Add_SelectionChanged({
        if ($script:UpdatingCats) { return }
        $it = $script:UI.StatusCombo.SelectedItem
        if ($it) { Set-WFStatusFilter ([string]$it.Tag) }
    })
    $ui.StatusCombo.Add_DropDownOpened({ Update-WFStatusCounts })
    $ui.CatCombo.Add_SelectionChanged({
        if ($script:UpdatingCats) { return }
        $it = $script:UI.CatCombo.SelectedItem
        $script:CategoryFilter = if ($it) { [string]$it.Tag } else { '' }
        Update-WFViews
    })
    # Odzivna postavitev
    $win.Add_SizeChanged({ Update-WFResponsive })
    $ui.LogHeader.Add_MouseLeftButtonUp({ param($s, $e) if ($e.OriginalSource -isnot [Windows.Controls.Button]) { Switch-WFLog } })
    $ui.SrcWinget.Add_Checked({ Set-WFSource 'winget' })
    $ui.SrcChoco.Add_Checked({ Set-WFSource 'choco' })
    $ui.BtnInstallChoco.Add_Click({
        $ans = [Windows.MessageBox]::Show($script:UI.Window, (tr 'msg.installChoco'), 'WinForge', 'YesNo', 'Question')
        if ($ans -ne 'Yes') { return }
        Start-WFJob -Work $script:JobScripts.InstallChoco -BusyText (tr 'ui.btn.installChoco') -OnDone {
            Update-WFHistory
            Start-WFRefresh
        }
    })
    $ui.BtnPortableChoco.Add_Click({
        $ans = [Windows.MessageBox]::Show($script:UI.Window, (tr 'msg.portableChoco' (Join-Path (Get-WFDataPath) 'choco')), 'WinForge', 'YesNo', 'Question')
        if ($ans -ne 'Yes') { return }
        Start-WFJob -Work $script:JobScripts.PortableChoco -BusyText (tr 'ui.btn.portableChoco') -OnDone {
            Update-WFHistory
            Start-WFRefresh
        }
    })
    $ui.ViewList.Add_Checked({ Set-WFView 'list' })
    $ui.ViewTiles.Add_Checked({ Set-WFView 'tiles' })

    $ui.SearchBox.Add_TextChanged({
        $script:FilterText = $script:UI.SearchBox.Text.Trim()
        Update-WFViews
    })
    $ui.ItemList.Add_SelectionChanged({
        $sel = $script:UI.ItemList.SelectedItem
        if (Test-WFIsItem $sel) { Show-WFDetail $sel }
    })
    $ui.TileList.Add_PreviewMouseLeftButtonUp({
        param($s, $e)
        $src = $e.OriginalSource
        if ($src -is [Windows.FrameworkElement] -and (Test-WFIsItem $src.DataContext)) { Show-WFDetail $src.DataContext }
    })
    # "Izberi prikazane": izbere vse, kar prikazujejo filtri (npr. Za čisto namestitev, Priporočeno, kategorija).
    $ui.BtnRecommended.Add_Click({ Select-WFVisible })
    # Ctrl+A = Označi vse / Odznači vse (razen med tipkanjem v iskalno polje)
    $ui.Window.Add_PreviewKeyDown({
        param($s, $e)
        if ($e.Key -eq 'A' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control' -and
            [Windows.Input.Keyboard]::FocusedElement -isnot [Windows.Controls.Primitives.TextBoxBase] -and
            $script:Views.ContainsKey($script:Page)) {
            Select-WFVisible; $e.Handled = $true
        }
    })
    $ui.BtnClear.Add_Click({
        if (-not $script:Items.ContainsKey($script:Page)) { return }
        $script:BulkSelect = $true; try { foreach ($i in $script:Items[$script:Page]) { $i.Selected = $false } } finally { $script:BulkSelect = $false }; Update-WFSelCount; Update-WFStatusCounts
    })
    $ui.BtnRefresh.Add_Click({ Start-WFRefresh })
    $ui.BtnLogToggle.Add_Click({ Switch-WFLog })
    $ui.BtnDetailClose.Add_Click({ Clear-WFDetail })
    $ui.BtnOpenPanel.Add_Click({ Open-WFPanel $script:OpenTarget })
    # Gumbi plošč (IsAction): klik odpre ploščo - v pogledu Gumbi in v podrobnem seznamu.
    $openAction = [Windows.RoutedEventHandler]{
        param($s, $e)
        $src = $e.OriginalSource
        if ($src -is [Windows.Controls.Button] -and (Test-WFIsItem $src.DataContext) -and $src.DataContext.IsAction) {
            $o = Get-WFProp $script:CatalogById.Repairs[$src.DataContext.Id] 'open' ''
            if ($o) { Open-WFPanel $o }
            Show-WFDetail $src.DataContext
        }
    }
    $ui.TileList.AddHandler([Windows.Controls.Primitives.ButtonBase]::ClickEvent, $openAction)
    $ui.ItemList.AddHandler([Windows.Controls.Primitives.ButtonBase]::ClickEvent, $openAction)

    $ui.BtnVerify.Add_Click({
        $it = $script:DetailItem
        if (-not $it -or $it.Kind -ne 'Apps') { return }
        $ans = [Windows.MessageBox]::Show($script:UI.Window, (tr 'msg.verifyConfirm' $it.Name), 'WinForge', 'YesNo', 'Question')
        if ($ans -ne 'Yes') { return }
        $wid = Get-WFPackageId $script:CatalogById.Apps[$it.Id] 'winget'
        if (-not $wid) { return }
        Start-WFDetailFetch 'verify' $wid $it.Id
        Show-WFDetail $it
    })
    $ui.BtnHomepage.Add_Click({ if ($script:HomepageUrl -match '^https?://') { Start-Process $script:HomepageUrl } })

    $ui.BtnPlan.Add_Click({
        Start-WFJob -Work $script:JobScripts.Plan -Params (Get-WFJobParams) -BusyText (tr 'ui.btn.plan') -OnDone {
            param($res)
            $plan = @(Get-WFPlanResult $res)
            if ($plan.Count -eq 0) { Write-WFUiLog (tr 'log.planNone'); return }
            Write-WFUiLog (tr 'log.planHeader' $plan.Count)
            foreach ($x in $plan) { Write-WFUiLog (tr 'log.planLine' "@kind.$($x.Kind)" $x.NameRef $x.ChangeRef) }
        }
    })

    $ui.BtnApply.Add_Click({
        $sel = Get-WFSelection
        if (($sel.Apps.Count + $sel.Tweaks.Count + $sel.Debloat.Count + $sel.Repairs.Count) -eq 0) {
            [void][Windows.MessageBox]::Show($script:UI.Window, (tr 'msg.selectFirst'), 'WinForge', 'OK', 'Information'); return
        }
        Start-WFJob -Work $script:JobScripts.Plan -Params (Get-WFJobParams) -BusyText (tr 'ui.btn.plan') -OnDone {
            param($res)
            $plan = @(Get-WFPlanResult $res)
            if ($plan.Count -eq 0) { Write-WFUiLog (tr 'log.noChanges'); return }
            $msg = tr 'msg.confirmApply' $plan.Count (Format-WFPlanText $plan 25)
            $ans = [Windows.MessageBox]::Show($script:UI.Window, $msg, (tr 'msg.confirmTitle'), 'YesNo', 'Question')
            if ($ans -ne 'Yes') { Write-WFUiLog (tr 'log.cancelled'); return }
            Start-WFJob -Work $script:JobScripts.Apply -Params (Get-WFJobParams) -BusyText (tr 'ui.btn.apply') -OnDone {
                foreach ($k in $script:TabKinds) { foreach ($x in $script:Items[$k]) { $x.Selected = $false } }
                $script:AppxCache = @{}
                Start-WFRefresh
            }
        }
    })

    $ui.BtnUndo.Add_Click({
        $b = $script:UI.HistoryList.SelectedItem
        if (-not $b) { [void][Windows.MessageBox]::Show($script:UI.Window, (tr 'msg.selectHistory'), 'WinForge', 'OK', 'Information'); return }
        $extra = if ($b.Restored) { tr 'msg.alreadyRestored' $b.Restored } else { '' }
        $ans = [Windows.MessageBox]::Show($script:UI.Window, ((tr 'msg.confirmUndo' $b.Changes $b.Created $b.Summary) + $extra), (tr 'msg.undoTitle'), 'YesNo', 'Warning')
        if ($ans -ne 'Yes') { return }
        Start-WFJob -Work $script:JobScripts.Undo -Params @{ Id = $b.Id } -BusyText (tr 'ui.btn.undo') -OnDone {
            Update-WFHistory
            Start-WFRefresh
        }
    })
    $ui.BtnOpenData.Add_Click({ Start-Process explorer.exe (Get-WFDataPath) })

    $ui.BtnSave.Add_Click({
        $dlg = New-Object Microsoft.Win32.SaveFileDialog
        $dlg.Filter = tr 'msg.profileFilter'
        $dlg.FileName = 'winforge-profile.json'
        if ($dlg.ShowDialog($script:UI.Window)) {
            $s = Get-WFSelection
            try {
                Export-WFProfile -Path $dlg.FileName -Name ([IO.Path]::GetFileNameWithoutExtension($dlg.FileName)) -Tweaks $s.Tweaks -Apps $s.Apps -Debloat $s.Debloat -Repairs $s.Repairs -PackageManager $script:Settings.source
            } catch { Write-WFUiLog $_.Exception.Message 'Error' }
        }
    })
    $ui.BtnLoad.Add_Click({
        $dlg = New-Object Microsoft.Win32.OpenFileDialog
        $dlg.Filter = tr 'msg.profileFilter'
        $profilesDir = Join-Path (Split-Path (Split-Path $script:ModuleRoot -Parent) -Parent) 'profiles'
        if (Test-Path $profilesDir) { $dlg.InitialDirectory = $profilesDir }
        if (-not $dlg.ShowDialog($script:UI.Window)) { return }
        try {
            $p = Import-WFProfile $dlg.FileName
            # Vir paketov iz profila; ob menjavi se stanje aplikacij osveži.
            if ($p.PackageManager -eq 'choco') { $script:UI.SrcChoco.IsChecked = $true } else { $script:UI.SrcWinget.IsChecked = $true }
            $map =@{ Apps = $p.Apps; Tweaks = $p.Tweaks; Debloat = $p.Debloat; Repairs = $p.Repairs }
            foreach ($k in $script:TabKinds) { foreach ($i in $script:Items[$k]) { $i.Selected = ($i.Selectable -and $map[$k] -contains $i.Id) } }
            Write-WFLog (tr 'log.profileLoaded' $p.Name) Ok
        } catch { Write-WFUiLog (tr 'log.profileError' $_.Exception.Message) 'Error' }
    })

    # Varovalka: nepričakovana napaka v obravnavi dogodka se zapiše v dnevnik, okno pa ostane odprto
    # (sicer WPF ob neujeti napaki zapre celoten program).
    $win.Dispatcher.add_UnhandledException({
        param($s, $e)
        $x = $e.Exception
        while ($x.InnerException -and -not ($x.PSObject.Properties['ErrorRecord'] -and $x.ErrorRecord)) { $x = $x.InnerException }
        $where = if ($x.PSObject.Properties['ErrorRecord'] -and $x.ErrorRecord) { ' [' + $x.ErrorRecord.InvocationInfo.ScriptName + ':' + $x.ErrorRecord.InvocationInfo.ScriptLineNumber + ']' } else { '' }
        try { Write-WFUiLog ($x.Message + $where) 'Error' } catch { }
        $e.Handled = $true
    })
    $win.Add_SourceInitialized({
        $script:Hwnd = (New-Object Windows.Interop.WindowInteropHelper $script:UI.Window).Handle
        $script:NativeType::SetDarkTitleBar($script:Hwnd, ($script:Settings.theme -eq 'dark'))
    })
    $win.Add_Closing({
        param($s, $e)
        if ($script:CurrentJob) {
            $ans = [Windows.MessageBox]::Show($script:UI.Window, (tr 'msg.closeBusy'), 'WinForge', 'YesNo', 'Warning')
            if ($ans -ne 'Yes') { $e.Cancel = $true; return }
        }
        $script:Settings.maximized = if ($script:UI.Window.WindowState -eq 'Maximized') { 'true' } else { 'false' }
        try { Save-WFSettings $script:Settings } catch { }
    })
    $win.Add_ContentRendered({
        Write-WFLog (tr 'log.ready') Ok
        if (-not $script:IsAdmin) { Write-WFLog (tr 'log.notAdmin') Warn }
        Set-WFBusy $false
        Update-WFSelCount
        $script:Started = $true
        Start-WFRefresh
    })
    #endregion

    # Privzeto maksimirano; upošteva zadnje stanje ob zaprtju.
    if ($script:Settings.maximized -ne 'false') { $win.WindowState = 'Maximized' }

    # Začetno stanje (sproži zgornje dogodke)
    if ($script:Settings.theme -eq 'light') { $ui.ThemeLight.IsChecked = $true } else { $ui.ThemeDark.IsChecked = $true }
    if ($script:Settings.lang -eq 'en') { $ui.LangEn.IsChecked = $true } else { $ui.LangSl.IsChecked = $true }
    if ($script:Settings.view -eq 'tiles') { $ui.ViewTiles.IsChecked = $true } else { $ui.ViewList.IsChecked = $true }
    if ($script:Settings.source -eq 'choco') { $ui.SrcChoco.IsChecked = $true } else { $ui.SrcWinget.IsChecked = $true }
    # Dnevnik je ob zagonu vedno zložen (zadnja vrstica ostane vidna v glavi).
    Switch-WFLog -Expand $false
    $ui.NavApps.IsChecked = $true

    $timer = New-Object Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(150)
    $timer.Add_Tick({ Invoke-WFTimerTick })
    $timer.Start()

    try {
        [void]$win.ShowDialog()
    } finally {
        $timer.Stop()
        try { $script:ItemType::remove_SelectedChanged($script:SelHandler) } catch { }
        $global:WFLogQueue = $null
        if ($script:CurrentJob) { try { $script:CurrentJob.PS.Stop() } catch { } }
    }
}
