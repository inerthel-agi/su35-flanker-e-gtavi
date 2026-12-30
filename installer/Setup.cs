using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using Forms = System.Windows.Forms;

[assembly: AssemblyTitle(Setup.Model + " Setup")]
[assembly: AssemblyDescription("Standalone " + Setup.Product + " for GTA VI 1.0.2.1")]
[assembly: AssemblyVersion("1.0.0.0")]

internal static class Setup
{
#if MAUS
    internal const string Product = "Maus", Model = "Panzerkampfwagen VIII Maus";
    const string Key = "maus", Installer = "Install-Maus.ps1", Aircraft = "maus";
    const string Success = "Maus installed. Spawn maus or maus_desert in Menyoo.";
#elif RAFALEB
    internal const string Product = "Rafale B", Model = "Dassault Rafale B";
    const string Key = "rafaleb", Installer = "Install-RafaleB.ps1", Aircraft = "rafaleb";
    const string Success = "Rafale B installed. Spawn rafaleb in Menyoo.";
#elif F15E
    internal const string Product = "F-15E", Model = "F-15E Strike Eagle";
    const string Key = "f15e", Installer = "Install-F15E.ps1", Aircraft = "f15e";
    const string Success = "F-15E installed. Spawn f15e in Menyoo and choose a livery.";
#elif SU57
    internal const string Product = "Su-57", Model = "Su-57 Felon";
    const string Key = "su57", Installer = "Install-Su57.ps1", Aircraft = "su57";
    const string Success = "Su-57 installed. Spawn su57 in Menyoo and choose a livery.";
#elif F16
    internal const string Product = "F-16C", Model = "F-16C Fighting Falcon";
    const string Key = "f16", Installer = "Install-F16.ps1", Aircraft = "f16falcon_gta5";
    const string Success = "F-16C installed. Spawn f16falcon_gta5 in Menyoo and choose a livery.";
#else
    internal const string Product = "Su-35S", Model = "Su-35S Flanker-E";
    const string Key = "su35", Installer = "Install-Su35.ps1", Aircraft = "su35";
    const string Success = "Su-35S installed. Spawn su35 in Menyoo and open Plugins for liveries and loadouts.";
#endif
    static Stream Resource(string name)
    {
        Stream s = typeof(Setup).Assembly.GetManifestResourceStream(name);
        if (s == null) throw new InvalidDataException("Missing setup resource: " + name);
        return s;
    }

    static string ReadText(string name)
    {
        using (var r = new StreamReader(Resource(name), Encoding.UTF8)) return r.ReadToEnd();
    }

    static string Target(string path)
    {
        if (String.IsNullOrWhiteSpace(path) || path.Contains("\""))
            throw new ArgumentException("Select a VISE installation folder.");
        string dest = Path.GetFullPath(path.Trim());
        if (dest.Length <= Path.GetPathRoot(dest).Length || !File.Exists(Path.Combine(dest, "vise_core.dll")))
            throw new ArgumentException("The selected folder does not contain vise_core.dll.");
        return dest.TrimEnd('\\', '/');
    }

    static void Extract(string dest)
    {
        using (Stream stream = Resource("package.zip"))
        using (var hash = SHA256.Create())
        {
            string actual = BitConverter.ToString(hash.ComputeHash(stream)).Replace("-", "");
            if (!String.Equals(actual, Payload.Hash, StringComparison.OrdinalIgnoreCase))
                throw new InvalidDataException("The embedded package failed its integrity check.");
            stream.Position = 0;
            using (var zip = new ZipArchive(stream, ZipArchiveMode.Read))
            {
                foreach (ZipArchiveEntry entry in zip.Entries)
                {
                    string path = Path.GetFullPath(Path.Combine(dest, entry.FullName));
                    if (!path.StartsWith(dest + "\\", StringComparison.OrdinalIgnoreCase) || entry.FullName.Contains(":"))
                        throw new InvalidDataException("Invalid package path.");
                    Directory.CreateDirectory(Path.GetDirectoryName(path));
                    entry.ExtractToFile(path);
                }
            }
        }
    }

    static string Execute(string mode, string directory)
    {
        if (mode != "--verify" && mode != "--install" && mode != "--uninstall")
            throw new ArgumentException("Unknown setup command.");
        string target = mode == "--verify" ? null : Target(directory);
        string temp = Path.GetFullPath(Path.GetTempPath());
        string stage = Path.Combine(temp, Key + "-" + Guid.NewGuid().ToString("N"));
        if (Directory.Exists(stage)) throw new IOException("Setup directory already exists.");
        Directory.CreateDirectory(stage);
        try
        {
            Extract(stage);
            string engine = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
            string args = "-NoProfile -NonInteractive -File \"" + Path.Combine(stage,Installer) + "\"";
            args += mode == "--verify" ? " -VerifyOnly" : " -Target \"" + target + "\"";
            if (mode == "--uninstall") args += " -Uninstall";
            var start = new ProcessStartInfo(engine, args) {
                UseShellExecute = false, CreateNoWindow = true, WindowStyle = ProcessWindowStyle.Hidden,
                RedirectStandardOutput = true, RedirectStandardError = true, WorkingDirectory = stage
            };
            using (var process = Process.Start(start))
            {
                Task<string> error = process.StandardError.ReadToEndAsync();
                string output = process.StandardOutput.ReadToEnd();
                process.WaitForExit();
                if (process.ExitCode != 0)
                    throw new InvalidOperationException(String.IsNullOrWhiteSpace(error.Result) ? output : error.Result.Trim());
                return output.Trim();
            }
        }
        finally
        {
            var folder = new DirectoryInfo(stage);
            if (folder.Exists && folder.Parent.FullName == temp.TrimEnd('\\') &&
                (folder.Attributes & FileAttributes.ReparsePoint) == 0) folder.Delete(true);
        }
    }

    static void ShowCredits(Window owner)
    {
        var box = new TextBox {
            IsReadOnly = true, TextWrapping = TextWrapping.Wrap, VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
            BorderThickness = new Thickness(0), Padding = new Thickness(24), FontSize = 14,
            Background = owner.Background, Foreground = owner.Foreground,
            Text = ReadText("license") + "\n\n" + ReadText("credits") + "\n\n" + ReadText("extras")
        };
        var dialog = new Window {
            Owner = owner, Title = Product + "  |  Credits and licenses", Content = box,
            Width = owner.ActualWidth, Height = Math.Min(540, SystemParameters.WorkArea.Height - 30),
            WindowStartupLocation = WindowStartupLocation.CenterOwner
        };
        dialog.ShowDialog();
    }

    internal static Window CreateWindow()
    {
        Window window;
        using (var xaml = Resource("Setup.xaml")) window = (Window)XamlReader.Load(xaml);
        window.MaxHeight = SystemParameters.WorkArea.Height - 20;
        var image = (Image)window.FindName("Aircraft");
        using (var img = Resource("aircraft.png"))
        {
            var photo = new BitmapImage();
            photo.BeginInit();
            photo.CacheOption = BitmapCacheOption.OnLoad;
            photo.StreamSource = img;
            photo.EndInit();
            photo.Freeze();
            image.Source = photo;
        }
        var target = (TextBox)window.FindName("Destination");
        var browse = (Button)window.FindName("Browse");
        var action = (Button)window.FindName("Action");
        var close = (Button)window.FindName("CloseSetup");
        var credits = (Button)window.FindName("Credits");
        var status = (TextBlock)window.FindName("Status");
#if F16 || SU57 || F15E || RAFALEB || MAUS
        window.Title = Product + " Setup";
        ((TextBlock)window.FindName("Model")).Text = Model;
        ((System.Windows.Documents.Run)window.FindName("Product")).Text = Product + " only";
#if MAUS
        ((System.Windows.Documents.Run)window.FindName("Features")).Text = "    /    6 liveries and the separate Maus Desert model";
        image.Height = 336;
#elif RAFALEB
        ((System.Windows.Documents.Run)window.FindName("Features")).Text = "    /    118-ED livery in 4K and twin afterburners";
        image.Height = 336;
#elif F15E
        ((System.Windows.Documents.Run)window.FindName("Features")).Text = "    /    3 liveries in 4K and twin afterburners";
        image.Height = 324;
#elif SU57
        ((System.Windows.Documents.Run)window.FindName("Features")).Text = "    /    6 liveries, working missile bays and Sukhoi HUD";
        image.Height = 324;
#else
        ((System.Windows.Documents.Run)window.FindName("Features")).Text = "    /    23 liveries, Razgriz 4K and Lockheed Martin HUD";
        image.Height = 314;
#endif
        image.Stretch = Stretch.UniformToFill;
        System.Windows.Automation.AutomationProperties.SetName(image, Model);
        status.Text = "Requires VISE for GTA VI 1.0.2.1 and Menyoo DX12 4.3.2.";
        action.Content = "Install " + Product;
#endif
        var progress = (ProgressBar)window.FindName("Progress");
        var normal = status.Foreground;
        bool busy = false, remove = false, hudOnly = false;
        Action refresh = delegate {
            bool valid = false, present = false;
            remove = false;
            hudOnly = false;
            status.Foreground = normal;
            try
            {
                string dir = Target(target.Text);
                valid = true;
                remove = File.Exists(Path.Combine(dir, "." + Key + "-backups", Key + ".json"));
                string vehicles = Path.Combine(dir, @"mods\stream\vehicles");
                present = Directory.Exists(Path.Combine(vehicles, Aircraft));
#if F16
                present = present || Directory.Exists(Path.Combine(vehicles, "f16falcon"));
#elif SU57
                hudOnly = present && Directory.Exists(Path.Combine(vehicles, "rafalem")) &&
                    (remove || !File.Exists(Path.Combine(dir, @"scripts\su57_hud.luau")));
#endif
                status.Text = hudOnly ? "Fleet Su-57 detected. Only the Sukhoi HUD will be " + (remove ? "removed." : "added.") :
                    remove ? Product + " installation found. Removal checks all installed files first." :
                    present ? Product + " detected. Check the existing installation without replacing its files." :
                    Directory.Exists(vehicles) ? "Setup will check existing vehicles and back up shared files before installation." :
                    "Only the " + Product + " will be added. Setup will back up any files it replaces.";
            }
            catch (Exception ex) { status.Text = ex.Message; }
            action.Content = hudOnly ? (remove ? "Remove HUD" : "Add Sukhoi HUD") :
                (remove ? "Uninstall " : present ? "Check " : "Install ") + Product;
            action.IsEnabled = valid && !busy;
        };
        target.TextChanged += delegate { refresh(); };
        browse.Click += delegate {
            using (var picker = new Forms.FolderBrowserDialog()) {
                picker.Description = "Choose the VISE runner folder containing vise_core.dll";
                picker.ShowNewFolderButton = false;
                if (Directory.Exists(target.Text)) picker.SelectedPath = target.Text;
                var parent = new Forms.NativeWindow();
                parent.AssignHandle(new System.Windows.Interop.WindowInteropHelper(window).Handle);
                try { if (picker.ShowDialog(parent) == Forms.DialogResult.OK) target.Text = picker.SelectedPath; }
                finally { parent.ReleaseHandle(); }
            }
        };
        close.Click += delegate { window.Close(); };
        window.Closing += delegate(object sender, System.ComponentModel.CancelEventArgs e) { e.Cancel = busy; };
        credits.Click += delegate { ShowCredits(window); };
        action.Click += async delegate {
            if (busy) return;
            bool uninstall = remove;
            string dest = target.Text;
            if (uninstall && MessageBox.Show(window, hudOnly ? "Remove only the Sukhoi HUD and keep the fleet?" :
                    "Remove the " + Product + " and restore the backed-up files?",
                    window.Title, MessageBoxButton.YesNo, MessageBoxImage.Question, MessageBoxResult.No) != MessageBoxResult.Yes) return;
            busy = true;
            action.IsEnabled = browse.IsEnabled = close.IsEnabled = target.IsEnabled = false;
            progress.IsIndeterminate = true;
            status.Foreground = normal;
            status.Text = uninstall ? "Checking and restoring files…" : "Checking the package and installing the " + Product + "…";
            try {
                string detail = await Task.Run(() => Execute(uninstall ? "--uninstall" : "--install", dest));
                busy = false;
                refresh();
                status.Foreground = Brushes.LightGreen;
                status.Text = detail.Contains("HUD only") ? (uninstall ? "Su-57 HUD removed. The fleet is unchanged." : "Su-57 HUD added. Existing aircraft files preserved.") :
                    uninstall ? Product + " removed. Original files restored." :
                    detail.Contains("Already installed") ? "The " + Product + " is already installed." : Success;
            }
            catch (Exception ex) {
                busy = false;
                refresh();
                status.Foreground = Brushes.LightSalmon;
                status.Text = "Setup stopped. " + ex.Message.Split('\r','\n')[0];
                MessageBox.Show(window, status.Text, window.Title, MessageBoxButton.OK, MessageBoxImage.Warning);
            }
            finally {
                progress.IsIndeterminate = false;
                browse.IsEnabled = close.IsEnabled = target.IsEnabled = true;
            }
        };
        return window;
    }

    [STAThread]
    public static int Main(string[] args)
    {
        try {
            if (args.Length == 0) return new Application().Run(CreateWindow());
            if (!((args.Length == 1 && args[0] == "--verify") ||
                  (args.Length == 2 && (args[0] == "--install" || args[0] == "--uninstall"))))
                throw new ArgumentException("Use --verify, --install <folder> or --uninstall <folder>.");
            Console.WriteLine(Execute(args[0], args.Length == 2 ? args[1] : null));
            return 0;
        }
        catch (Exception ex) {
            if (args.Length == 0) MessageBox.Show(ex.Message, Product + " Setup", MessageBoxButton.OK, MessageBoxImage.Error);
            else Console.Error.WriteLine(ex.Message);
            return 1;
        }
    }
}
