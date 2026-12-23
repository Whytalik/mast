using System.Diagnostics;
using System.IO.Pipes;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json.Nodes;

namespace Mast.Core;

/// One question to the service and its answer, a line of JSON each.
public static partial class Link
{
    public const string Name = "mast";
    public const int Largest = 1_000_000;

    [LibraryImport("kernel32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool GetNamedPipeServerProcessId(SafeHandle pipe, out int pid);

    /// Null when the service does not answer.
    public static async Task<JsonObject?> Ask(JsonObject question, string name = Name, int seconds = 10)
    {
        try
        {
            using var limit = new CancellationTokenSource(TimeSpan.FromSeconds(seconds));
            await using var pipe = new NamedPipeClientStream(".", name, PipeDirection.InOut, PipeOptions.Asynchronous);
            await pipe.ConnectAsync(limit.Token);
            // While the service is down anyone could open a pipe with this name and collect PINs. Services run in session 0.
            if (name == Name && OperatingSystem.IsWindows())
            {
                if (!GetNamedPipeServerProcessId(pipe.SafePipeHandle, out var pid)) return null;
                using var server = Process.GetProcessById(pid);
                if (server.SessionId != 0) return null;
            }
            await pipe.WriteAsync(Encoding.UTF8.GetBytes(question.ToJsonString() + "\n"), limit.Token);
            return await ReadLine(pipe, limit.Token) is { } line ? JsonNode.Parse(line) as JsonObject : null;
        }
        catch (Exception e) when (e is IOException or OperationCanceledException or TimeoutException or UnauthorizedAccessException or ArgumentException or InvalidOperationException or System.Text.Json.JsonException) { return null; }
    }

    public static async Task<string?> ReadLine(Stream s, CancellationToken stop)
    {
        var all = new MemoryStream();
        var part = new byte[8192];
        while (all.Length < Largest)
        {
            var n = await s.ReadAsync(part, stop);
            if (n == 0) return null;
            var end = Array.IndexOf(part, (byte)'\n', 0, n);
            all.Write(part, 0, end < 0 ? n : end);
            if (end >= 0) return Encoding.UTF8.GetString(all.ToArray());
        }
        return null;
    }
}
