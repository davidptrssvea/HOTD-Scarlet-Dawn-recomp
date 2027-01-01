using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Windows.Forms;
using System.Reflection;

[assembly: AssemblyTitle("Scarlet Dawn Launcher")]
[assembly: AssemblyDescription("Launch Scarlet Dawn or prepare a local installation for RecompLauncher")]
[assembly: AssemblyProduct("Scarlet Dawn PC Local Builder")]
[assembly: AssemblyVersion("1.0.32.0")]
[assembly: AssemblyFileVersion("1.0.32.0")]

internal static class Launcher
{
    private static string FailureHint(string details)
    {
        if (details.Contains("PSSecurityException") ||
            (details.Contains("UnauthorizedAccess") && details.Contains("SecurityError")))
            return "PowerShell blocked a script. Check the log for signature or execution policy errors (#28, #32). " +
                "Keep Windows protection enabled. If reporting this, share the error and FullyQualifiedErrorId with private paths removed.";
        if (details.Contains("UnauthorizedAccess"))
            return "Windows denied access. Check file permissions and Windows Security protection history.";
        return "";
    }

    private static void ReportFailure(string root, string script, int code, string details)
    {
        string summary = Path.GetFileName(script) + " exited with code " + code + ".";
        string hint = FailureHint(details);
        if (hint.Length != 0) summary += "\n" + hint;
        string log = null;
        foreach (string folder in new[] {
            Path.Combine(root, "Local", "Logs"),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Scarlet Dawn", "Logs") })
        {
            try
            {
                Directory.CreateDirectory(folder);
                string file = Path.Combine(folder, "Launcher-" + DateTime.UtcNow.ToString("yyyyMMdd-HHmmss-fff") +
                    "-" + Process.GetCurrentProcess().Id + ".log");
                File.WriteAllText(file, summary + Environment.NewLine + details, Encoding.UTF8);
                log = file;
                break;
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
        string first = details.Trim().Replace("\r", "").Replace("\n", " ");
        if (first.Length > 300) first = first.Substring(0, 300) + "...";
        MessageBox.Show(summary + "\n\n" + first + "\n\n" +
            (log == null ? "Could not write a launcher log." : "Details saved to\n" + log),
            "Scarlet Dawn", MessageBoxButtons.OK, MessageBoxIcon.Error);
    }

    [STAThread]
    private static int Main(string[] args)
    {
        bool prepare = Array.Exists(args, arg => arg == "--recomplauncher-prepare");
        bool managedPlay = Array.Exists(args, arg => arg == "--recomplauncher-play");
        bool managed = prepare || managedPlay;
        try
        {
            string root = AppDomain.CurrentDomain.BaseDirectory;
            string script = Path.Combine(root, prepare ? "setup.ps1" : "scarlet-menu.ps1");
            if (!File.Exists(script))
                throw new FileNotFoundException("Missing " + Path.GetFileName(script) +
                    ". Run Setup.cmd from a complete release to repair this installation.");
            string powershell = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
            bool direct = Array.Exists(args, arg =>
                String.Equals(arg, "--no-launcher", StringComparison.OrdinalIgnoreCase) ||
                String.Equals(arg, "--skip-launcher", StringComparison.OrdinalIgnoreCase));
            bool settings = Array.Exists(args, arg => String.Equals(arg, "--settings", StringComparison.OrdinalIgnoreCase));
            string mode = managed ? " -RecompLauncher" :
                direct ? " -StartMode Play" : settings ? " -StartMode Settings" : "";
            var start = new ProcessStartInfo(powershell)
            {
                Arguments = "-NoProfile -ExecutionPolicy RemoteSigned -STA -File \"" + script + "\"" + mode,
                WorkingDirectory = root,
                UseShellExecute = false,
                CreateNoWindow = true,
                RedirectStandardOutput = managed,
                RedirectStandardError = true
            };
            if (managed)
            {
                start.StandardOutputEncoding = Encoding.UTF8;
                start.StandardErrorEncoding = Encoding.UTF8;
            }
            using (Process child = Process.Start(start))
            {
                if (!managed)
                {
                    // Drain errors while the hidden child runs. Never report success
                    // just because PowerShell itself started.
                    var details = new StringBuilder();
                    child.ErrorDataReceived += (sender, line) => {
                        if (line.Data != null && details.Length < 32768)
                            details.AppendLine(line.Data.Substring(0, Math.Min(line.Data.Length, 32768 - details.Length)));
                    };
                    child.BeginErrorReadLine();
                    child.WaitForExit();
                    if (child.ExitCode != 0)
                        ReportFailure(root, script, child.ExitCode, details.ToString());
                    return child.ExitCode;
                }
                using (var output = new StreamWriter(Console.OpenStandardOutput(), new UTF8Encoding(false)))
                using (var errors = new StreamWriter(Console.OpenStandardError(), new UTF8Encoding(false)))
                {
                    output.AutoFlush = errors.AutoFlush = true;
                    child.OutputDataReceived += (sender, line) => { if (line.Data != null) output.WriteLine(line.Data); };
                    child.ErrorDataReceived += (sender, line) => { if (line.Data != null) errors.WriteLine(line.Data); };
                    child.BeginOutputReadLine();
                    child.BeginErrorReadLine();
                    child.WaitForExit();
                }
                return child.ExitCode;
            }
        }
        catch (Exception error)
        {
            if (managed) Console.Error.WriteLine(error.Message);
            else MessageBox.Show(error.Message, "Scarlet Dawn", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}
