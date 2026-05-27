using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Security.Principal;

internal static class Program
{
    private const string PayloadResourceName = "payload.zip";

    private static int Main()
    {
        string extractRoot = Path.Combine(@"C:\Temp", "GuestProfileResetSetupPackage");
        string setupBatch = Path.Combine(extractRoot, "Setup_Guest_Profile_Reset.bat");

        Console.Title = "Guest Profile Reset Setup";
        Console.WriteLine("Guest Profile Reset Setup");
        Console.WriteLine("=========================");
        Console.WriteLine();

        if (!IsAdministrator())
        {
            Console.WriteLine("Requesting Administrator elevation...");
            ProcessStartInfo startInfo = new ProcessStartInfo();
            startInfo.FileName = Assembly.GetExecutingAssembly().Location;
            startInfo.UseShellExecute = true;
            startInfo.Verb = "runas";
            Process.Start(startInfo);
            return 0;
        }

        Console.WriteLine("Administrator rights confirmed.");
        Console.WriteLine("Extracting setup files to: " + extractRoot);

        Directory.CreateDirectory(extractRoot);
        CleanDirectory(extractRoot);
        Directory.CreateDirectory(extractRoot);

        Stream payload = Assembly.GetExecutingAssembly().GetManifestResourceStream(PayloadResourceName);
        if (payload == null)
        {
            Console.Error.WriteLine("Embedded setup payload was not found.");
            Pause();
            return 1;
        }

        using (payload)
        using (ZipArchive archive = new ZipArchive(payload, ZipArchiveMode.Read))
        {
            foreach (ZipArchiveEntry entry in archive.Entries)
            {
                string destination = Path.GetFullPath(Path.Combine(extractRoot, entry.FullName));
                if (!destination.StartsWith(Path.GetFullPath(extractRoot), StringComparison.OrdinalIgnoreCase))
                {
                    throw new InvalidOperationException("Blocked unsafe archive path: " + entry.FullName);
                }

                if (String.IsNullOrEmpty(entry.Name))
                {
                    Directory.CreateDirectory(destination);
                    continue;
                }

                string parent = Path.GetDirectoryName(destination);
                if (!String.IsNullOrEmpty(parent))
                {
                    Directory.CreateDirectory(parent);
                }
                entry.ExtractToFile(destination, true);
            }
        }

        if (!File.Exists(setupBatch))
        {
            Console.Error.WriteLine("Setup batch was not found after extraction: " + setupBatch);
            Pause();
            return 1;
        }

        Console.WriteLine("Starting setup...");
        Console.WriteLine();

        ProcessStartInfo setupInfo = new ProcessStartInfo();
        setupInfo.FileName = "cmd.exe";
        setupInfo.Arguments = "/c \"\"" + setupBatch + "\"\"";
        setupInfo.WorkingDirectory = extractRoot;
        setupInfo.UseShellExecute = false;

        Process setup = Process.Start(setupInfo);
        if (setup == null)
        {
            Console.Error.WriteLine("Could not start setup batch.");
            Pause();
            return 1;
        }

        setup.WaitForExit();
        return setup.ExitCode;
    }

    private static bool IsAdministrator()
    {
        WindowsIdentity identity = WindowsIdentity.GetCurrent();
        WindowsPrincipal principal = new WindowsPrincipal(identity);
        return principal.IsInRole(WindowsBuiltInRole.Administrator);
    }

    private static void CleanDirectory(string path)
    {
        if (!Directory.Exists(path))
        {
            return;
        }

        foreach (string file in Directory.GetFiles(path, "*", SearchOption.AllDirectories))
        {
            File.SetAttributes(file, FileAttributes.Normal);
        }

        Directory.Delete(path, true);
    }

    private static void Pause()
    {
        Console.WriteLine();
        Console.WriteLine("Press any key to close.");
        Console.ReadKey(true);
    }
}
