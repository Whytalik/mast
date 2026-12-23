using System.IO.Pipes;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Mast.Core;

namespace Mast.Service;

/// The named pipe the app talks to. Any user of this computer may ask, nobody over the network.
sealed class Server(Engine engine, string name, bool trial)
{
    const int Lines = 8;

    NamedPipeServerStream Open(bool first)
    {
        var rules = new PipeSecurity();
        void Rule(WellKnownSidType who, PipeAccessRights what, AccessControlType how) => rules.AddAccessRule(new(new SecurityIdentifier(who, null), what, how));
        Rule(WellKnownSidType.NetworkSid, PipeAccessRights.FullControl, AccessControlType.Deny);
        Rule(WellKnownSidType.AuthenticatedUserSid, PipeAccessRights.ReadWrite, AccessControlType.Allow);
        Rule(WellKnownSidType.LocalSystemSid, PipeAccessRights.FullControl, AccessControlType.Allow);
        if (trial) rules.AddAccessRule(new(WindowsIdentity.GetCurrent().User!, PipeAccessRights.FullControl, AccessControlType.Allow));
        return NamedPipeServerStreamAcl.Create(name, PipeDirection.InOut, Lines, PipeTransmissionMode.Byte,
            PipeOptions.Asynchronous | (first ? PipeOptions.FirstPipeInstance : 0), 0, 0, rules);
    }

    public async Task Run(CancellationToken stop)
    {
        var first = Open(true);
        await Task.WhenAll(Enumerable.Range(0, Lines).Select(i => Listen(i == 0 ? first : Open(false), stop)));
    }

    async Task Listen(NamedPipeServerStream pipe, CancellationToken stop)
    {
        await using (pipe)
            while (!stop.IsCancellationRequested)
            {
                try
                {
                    await pipe.WaitForConnectionAsync(stop);
                    using var limit = CancellationTokenSource.CreateLinkedTokenSource(stop);
                    limit.CancelAfter(TimeSpan.FromSeconds(5));   // a client that says nothing must not hold the line
                    if (await Link.ReadLine(pipe, limit.Token) is { } line && JsonNode.Parse(line) is JsonObject q)
                    {
                        await pipe.WriteAsync(Encoding.UTF8.GetBytes(engine.Answer(q).ToJsonString() + "\n"), limit.Token);
                        await Link.ReadLine(pipe, limit.Token);   // until the client has read it and closed
                    }
                }
                catch (Exception e) when (e is IOException or OperationCanceledException or JsonException or ArgumentException) { }
                if (pipe.IsConnected) pipe.Disconnect(); else try { pipe.Disconnect(); } catch (InvalidOperationException) { }
            }
    }
}
