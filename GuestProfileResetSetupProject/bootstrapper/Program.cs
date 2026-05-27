using System.Diagnostics;
using System.IO.Compression;
using System.Reflection;
using System.Security.Principal;

const string payloadResourceName = "payload.zip";
var extractRoot = Path.Combine(@"C:\Temp", "GuestProfileResetSetupPackage");
var setupBatch = Path.Combine(extractRoot, "Setup_Guest_Profile_Reset.bat");

Console.Title = "Guest Profile Reset Setup";
Console.WriteLine("Guest Profile Reset Setup");
Console.WriteLine("=========================");
Console.WriteLine();

if (!IsAdministrator())
{
    Console.WriteLine("Requesting Administrator elevation...");
    var startInfo = new ProcessStartInfo
    {
        FileName = Environment.ProcessPath ?? Assembly.GetExecutingAssembly().Location,
        UseShellExecute = true,
        Verb = "runas"
    };
    Process.Start(startInfo);
    return 0;
}

Console.WriteLine("Administrator rights confirmed.");
Console.WriteLine($"Extracting setup files to: {extractRoot}");

Directory.CreateDirectory(extractRoot);
CleanDirectory(extractRoot);
Directory.CreateDirectory(extractRoot);

using var payload = Assembly.GetExecutingAssembly().GetManifestResourceStream(payloadResourceName);
if (payload is null)
{
    Console.Error.WriteLine("Embedded setup payload was not found.");
    Pause();
    return 1;
}

using (var archive = new ZipArchive(payload, ZipArchiveMode.Read))
{
    foreach (var entry in archive.Entries)
    {
        var destination = Path.GetFullPath(Path.Combine(extractRoot, entry.FullName));
        if (!destination.StartsWith(Path.GetFullPath(extractRoot), StringComparison.OrdinalIgnoreCase))
        {
            throw new InvalidOperationException($"Blocked unsafe archive path: {entry.FullName}");
        }

        if (string.IsNullOrEmpty(entry.Name))
        {
            Directory.CreateDirectory(destination);
            continue;
        }

        Directory.CreateDirectory(Path.GetDirectoryName(destination)!);
        entry.ExtractToFile(destination, overwrite: true);
    }
}

if (!File.Exists(setupBatch))
{
    Console.Error.WriteLine($"Setup batch was not found after extraction: {setupBatch}");
    Pause();
    return 1;
}

Console.WriteLine("Starting setup...");
Console.WriteLine();

var setup = Process.Start(new ProcessStartInfo
{
    FileName = "cmd.exe",
    Arguments = "/c \"\"" + setupBatch + "\"\"",
    WorkingDirectory = extractRoot,
    UseShellExecute = false
});

if (setup is null)
{
    Console.Error.WriteLine("Could not start setup batch.");
    Pause();
    return 1;
}

setup.WaitForExit();
return setup.ExitCode;

static bool IsAdministrator()
{
    using var identity = WindowsIdentity.GetCurrent();
    var principal = new WindowsPrincipal(identity);
    return principal.IsInRole(WindowsBuiltInRole.Administrator);
}

static void CleanDirectory(string path)
{
    if (!Directory.Exists(path))
    {
        return;
    }

    foreach (var file in Directory.GetFiles(path, "*", SearchOption.AllDirectories))
    {
        File.SetAttributes(file, FileAttributes.Normal);
    }

    Directory.Delete(path, recursive: true);
}

static void Pause()
{
    Console.WriteLine();
    Console.WriteLine("Press any key to close.");
    Console.ReadKey(intercept: true);
}
