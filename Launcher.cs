using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Windows.Forms;
using System.Reflection;

[assembly: AssemblyTitle("Scarlet Dawn Launcher")]
[assembly: AssemblyDescription("Launch Scarlet Dawn or prepare a local installation for RecompLauncher")]
[assembly: AssemblyProduct("Scarlet Dawn PC Local Builder")]
[assembly: AssemblyVersion("1.0.30.0")]
[assembly: AssemblyFileVersion("1.0.30.0")]

internal static class Launcher
{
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
                RedirectStandardError = managed
            };
            if (managed)
            {
                start.StandardOutputEncoding = Encoding.UTF8;
                start.StandardErrorEncoding = Encoding.UTF8;
            }
            using (Process child = Process.Start(start))
            {
                if (!managed) return 0;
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
