using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Net;
using System.Net.NetworkInformation;
using System.Threading;
using System.Threading.Tasks;

namespace PortKnocker
{
    /// <summary>
    /// Polls the system's TCP connection table once a second and reports new outgoing
    /// connections (SYN sent or established) to any of the watched ports.
    /// Uses .NET's connection table API, and falls back to parsing `netstat -an -p tcp`
    /// if that API isn't available on this Mac.
    /// </summary>
    public class ConnectionMonitor : IDisposable
    {
        private readonly TimeSpan _interval = TimeSpan.FromSeconds(1);
        private CancellationTokenSource? _cts;
        private readonly object _lock = new();

        private readonly HashSet<string> _seen = new(); // key: remoteIP:remotePort:state
        private bool _useNetstat;
        private bool _loggedScanError;

        public bool Enabled { get; private set; }

        public event Action<string, int>? NewOutboundConnection; // remoteIp, remotePort

        public List<int> WatchPorts { get; } = new() { 8291 };

        private readonly record struct Conn(string RemoteIp, int RemotePort, TcpState State);

        public void Start()
        {
            if (Enabled) return;
            Enabled = true;
            _cts = new CancellationTokenSource();
            _ = Task.Run(() => LoopAsync(_cts.Token));
        }

        public void Stop()
        {
            Enabled = false;
            _cts?.Cancel();
        }

        private async Task LoopAsync(CancellationToken ct)
        {
            while (!ct.IsCancellationRequested)
            {
                try
                {
                    ScanOnce();
                }
                catch (Exception ex)
                {
                    if (!_loggedScanError) { _loggedScanError = true; Logger.File($"[ConnectionMonitor] {ex}"); }
                }

                try { await Task.Delay(_interval, ct); } catch (OperationCanceledException) { }
            }
        }

        private List<Conn> ReadConnections()
        {
            if (!_useNetstat)
            {
                try
                {
                    return IPGlobalProperties.GetIPGlobalProperties().GetActiveTcpConnections()
                        .Select(c => new Conn(Normalize(c.RemoteEndPoint.Address), c.RemoteEndPoint.Port, c.State))
                        .ToList();
                }
                catch (Exception ex)
                {
                    _useNetstat = true;
                    Logger.File($"[ConnectionMonitor] Connection table API unavailable, using netstat: {ex.Message}");
                }
            }
            return ReadConnectionsFromNetstat();
        }

        private static string Normalize(IPAddress a) =>
            (a.IsIPv4MappedToIPv6 ? a.MapToIPv4() : a).ToString();

        // Parses lines like:
        // tcp4       0      0  192.168.1.5.52344      203.0.113.10.8291      SYN_SENT
        private static List<Conn> ReadConnectionsFromNetstat()
        {
            var psi = new ProcessStartInfo("/usr/sbin/netstat", "-an -p tcp")
            {
                RedirectStandardOutput = true,
                UseShellExecute = false,
                CreateNoWindow = true
            };
            using var p = Process.Start(psi)!;
            var output = p.StandardOutput.ReadToEnd();
            p.WaitForExit(3000);

            var result = new List<Conn>();
            foreach (var line in output.Split('\n'))
            {
                var cols = line.Split(' ', StringSplitOptions.RemoveEmptyEntries);
                if (cols.Length < 6 || !cols[0].StartsWith("tcp", StringComparison.Ordinal)) continue;

                var foreign = cols[4];
                int dot = foreign.LastIndexOf('.');
                if (dot <= 0 || !int.TryParse(foreign[(dot + 1)..], out var port)) continue;
                var ip = foreign[..dot];
                var pct = ip.IndexOf('%'); // IPv6 scope, e.g. fe80::1%lo0
                if (pct >= 0) ip = ip[..pct];
                if (!IPAddress.TryParse(ip, out var addr)) continue;

                TcpState state = cols[5] switch
                {
                    "SYN_SENT" => TcpState.SynSent,
                    "ESTABLISHED" => TcpState.Established,
                    "SYN_RECEIVED" => TcpState.SynReceived,
                    "TIME_WAIT" => TcpState.TimeWait,
                    "CLOSE_WAIT" => TcpState.CloseWait,
                    "LISTEN" => TcpState.Listen,
                    _ => TcpState.Unknown
                };
                result.Add(new Conn(Normalize(addr), port, state));
            }
            return result;
        }

        private void ScanOnce()
        {
            var conns = ReadConnections();
            List<int> watch;
            lock (_lock) watch = WatchPorts.ToList();

            foreach (var c in conns)
            {
                if (!watch.Contains(c.RemotePort)) continue;
                var key = $"{c.RemoteIp}:{c.RemotePort}:{c.State}";

                bool isNew;
                lock (_lock) isNew = _seen.Add(key);

                // First time seeing this connection state; if it's SynSent/Established, notify.
                if (isNew && (c.State == TcpState.SynSent || c.State == TcpState.Established))
                    NewOutboundConnection?.Invoke(c.RemoteIp, c.RemotePort);
            }

            // Forget connections that are gone so the set doesn't grow forever.
            var currentKeys = new HashSet<string>(
                conns.Where(c => watch.Contains(c.RemotePort))
                     .Select(c => $"{c.RemoteIp}:{c.RemotePort}:{c.State}"));

            lock (_lock) _seen.RemoveWhere(k => !currentKeys.Contains(k));
        }

        public void SetWatchPorts(IEnumerable<int> ports)
        {
            lock (_lock)
            {
                WatchPorts.Clear();
                WatchPorts.AddRange(ports);
            }
        }

        public void Dispose() => Stop();
    }
}
