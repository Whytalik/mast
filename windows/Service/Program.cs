// The service of Mast. It alone holds the settings and the PIN, and it alone writes to the hosts file and the browser rules.
//   Mast.Service --remove      take the section and the rules out again, for the uninstaller
//   Mast.Service --reset-pin   for an administrator
// Without administrator rights every path must be given, so that a trial cannot touch the real ones:
//   --dir <folder> --hosts <file> --registry <key under HKCU> --pipe <name>
using System.Security.Principal;
using System.ServiceProcess;
using Mast.Core;
using Mast.Service;
using Microsoft.Win32;

string? Given(string name) { var i = Array.IndexOf(args, name); return i >= 0 && i + 1 < args.Length ? args[i + 1] : null; }

string? dir = Given("--dir"), hosts = Given("--hosts"), registry = Given("--registry"), pipe = Given("--pipe");
var given = new[] { dir, hosts, registry, pipe }.Count(x => x != null);
if (given is > 0 and < 4) { Console.Error.WriteLine("Give all of --dir, --hosts, --registry and --pipe, or none."); return 64; }
if (given == 0 && !new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator))
{
    Console.Error.WriteLine("Not an administrator: give --dir, --hosts, --registry and --pipe.");
    return 64;
}

var trial = given == 4;
var folder = dir ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Mast");
Store.Prepare(folder, trial);
var store = new Store(folder);
var engine = new Engine(store, new Hosts(hosts ?? Path.Combine(Environment.SystemDirectory, @"drivers\etc\hosts"), !trial),
    new Policies(trial ? Registry.CurrentUser : Registry.LocalMachine, registry ?? @"SOFTWARE\Policies", store));

if (args.Contains("--reset-pin")) { store.Pin = null; return 0; }
if (args.Contains("--remove")) return engine.Remove() ? 0 : 1;

var server = new Server(engine, pipe ?? Link.Name, trial);
if (WindowsServiceHelper.IsService) { ServiceBase.Run(new WindowsService(engine, server)); return 0; }

using var stop = new CancellationTokenSource();
Console.CancelKeyPress += (_, e) => { e.Cancel = true; stop.Cancel(); };
await Task.WhenAll(engine.Run(stop.Token), server.Run(stop.Token));
return 0;

static class WindowsServiceHelper
{
    public static bool IsService => System.Diagnostics.Process.GetCurrentProcess().SessionId == 0 && !Environment.UserInteractive;
}

sealed class WindowsService(Engine engine, Server server) : ServiceBase
{
    readonly CancellationTokenSource stop = new();
    Task running = Task.CompletedTask;

    protected override void OnStart(string[] args) => running = Task.WhenAll(Task.Run(() => engine.Run(stop.Token)), Task.Run(() => server.Run(stop.Token)));
    protected override void OnStop() { stop.Cancel(); running.Wait(TimeSpan.FromSeconds(10)); }
}
