using System;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Threading;
using System.Threading.Tasks;

public sealed class SessionMeter : IDisposable {
    private readonly TcpListener listener;
    private readonly int adbPort;
    private readonly CancellationTokenSource stop = new CancellationTokenSource();
    private long received, sent, frameTime, frameArrival;
    private long offset, uncertainty;
    public int Port { get { return ((IPEndPoint)listener.LocalEndpoint).Port; } }
    public int AdbPort { get { return adbPort; } }
    public long Bytes { get { return Interlocked.Read(ref received) + Interlocked.Read(ref sent); } }
    public static long Now { get { return (long)(Stopwatch.GetTimestamp() * (1000000.0 / Stopwatch.Frequency)); } }
    public SessionMeter(int port) {
        adbPort = port;
        listener = new TcpListener(IPAddress.Loopback,0);
        listener.Start();
        Task.Run((Func<Task>)Listen);
    }
    public void Calibrate(long phone, long start, long end) {
        offset = start + (end-start)/2 - phone;
        uncertainty = (end-start)/2;
    }
    public string FrameDelay {
        get {
            long arrival = Interlocked.Read(ref frameArrival);
            long age = arrival - Interlocked.Read(ref frameTime) - offset;
            if (uncertainty == 0 || age < -uncertainty || age > 3000000 || Now - arrival > 5000000) return "-";
            return String.Format("{0} ±{1} ms",Math.Max(0,age/1000),uncertainty/1000);
        }
    }
    private async Task Listen() {
        try {
            while (!stop.IsCancellationRequested) {
                var client = await listener.AcceptTcpClientAsync().ConfigureAwait(false);
                StartConnection(client,true);
            }
        } catch (ObjectDisposedException) {} catch (SocketException) {}
    }
    private void StartConnection(TcpClient client, bool video) {
        Task.Run(() => Connect(client,video));
    }
    private async Task Connect(TcpClient client, bool video) {
        using (client)
        using (var server = new TcpClient()) {
            try {
                await server.ConnectAsync(IPAddress.Loopback,adbPort).ConfigureAwait(false);
                client.NoDelay = server.NoDelay = true;
                var a = client.GetStream();
                var b = server.GetStream();
                var read = Pump(b,a,true,video);
                var write = Pump(a,b,false,false);
                await Task.WhenAny(read,write).ConfigureAwait(false);
            } catch (IOException) {} catch (SocketException) {} catch (ObjectDisposedException) {}
        }
    }
    private async Task Pump(Stream source, Stream dest, bool incoming, bool video) {
        var buffer = new byte[65536];
        var frames = video ? new FrameReader(this) : null;
        while (!stop.IsCancellationRequested) {
            int n = await source.ReadAsync(buffer,0,buffer.Length,stop.Token).ConfigureAwait(false);
            if (n == 0) break;
            if (incoming) Interlocked.Add(ref received,n);
            else Interlocked.Add(ref sent,n);
            if (frames != null) frames.Feed(buffer,n);
            await dest.WriteAsync(buffer,0,n,stop.Token).ConfigureAwait(false);
        }
    }
    public void Dispose() {
        stop.Cancel();
        listener.Stop();
    }
    private sealed class FrameReader {
        private readonly SessionMeter meter;
        // Scrcpy 4.1 forward tunnel: dummy byte, 64-byte name,
        // four-byte codec ID and 12-byte video session header.
        private int skip = 81;
        private int captured;
        private readonly byte[] prefix = new byte[81];
        private int used;
        private readonly byte[] header = new byte[12];
        private long stamp;
        public FrameReader(SessionMeter meter) { this.meter = meter; }
        public void Feed(byte[] data,int count) {
            if (captured < prefix.Length) {
                int takePrefix = Math.Min(count,prefix.Length-captured);
                Array.Copy(data,0,prefix,captured,takePrefix);
                captured += takePrefix;
                if (captured == prefix.Length) {
                    string codec = System.Text.Encoding.ASCII.GetString(prefix,65,4);
                    if (codec != "h264" && codec != "h265" && !codec.StartsWith("av1")) { skip = Int32.MaxValue; return; }
                }
            }
            int start = 0;
            while (start < count) {
                if (skip > 0) {
                    int size = Math.Min(skip,count-start);
                    start += size;
                    skip -= size;
                    if (skip == 0 && stamp > 0) {
                        Interlocked.Exchange(ref meter.frameTime,stamp);
                        Interlocked.Exchange(ref meter.frameArrival,Now);
                        stamp = 0;
                    }
                    continue;
                }
                int take = Math.Min(12-used,count-start);
                Array.Copy(data,start,header,used,take);
                start += take;
                used += take;
                if (used < 12) continue;
                used = 0;


                long pts = 0;
                for (int i=0;i<8;i++) pts = (pts<<8) | header[i];
                skip = (header[8]<<24) | (header[9]<<16) | (header[10]<<8) | header[11];
                if (skip < 0 || skip > 64*1024*1024) { skip = Int32.MaxValue; return; }
                if (pts > 0) stamp = pts & 0x3fffffffffffffffL;
            }
        }
    }
}
