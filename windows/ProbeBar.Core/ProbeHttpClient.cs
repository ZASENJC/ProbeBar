using System.Net.Security;
using System.Net.WebSockets;
using System.Text;

namespace ProbeBar.Core;

public sealed class ProbeHttpClient : IDisposable
{
    public const string DefaultUserAgent = "ProbeBar/1.0";

    private readonly HttpClient _http;
    private readonly string _userAgent;
    private readonly bool _acceptInvalidCerts;

    public ProbeHttpClient(string customUserAgent = "", bool acceptInvalidCerts = false, double timeoutSecs = 10)
    {
        _userAgent = string.IsNullOrWhiteSpace(customUserAgent) ? DefaultUserAgent : customUserAgent.Trim();
        _acceptInvalidCerts = acceptInvalidCerts;

        var handler = new SocketsHttpHandler
        {
            PooledConnectionLifetime = TimeSpan.FromMinutes(2),
            AutomaticDecompression = System.Net.DecompressionMethods.All
        };
        if (acceptInvalidCerts)
        {
            handler.SslOptions = new SslClientAuthenticationOptions
            {
                RemoteCertificateValidationCallback = (_, _, _, _) => true
            };
        }
        _http = new HttpClient(handler)
        {
            Timeout = TimeSpan.FromSeconds(Math.Max(2, timeoutSecs))
        };
        _http.DefaultRequestHeaders.TryAddWithoutValidation("User-Agent", _userAgent);
    }

    public async Task<(int StatusCode, byte[] Body)> GetAsync(
        string url,
        IReadOnlyDictionary<string, string>? headers = null,
        CancellationToken ct = default)
    {
        using var req = new HttpRequestMessage(HttpMethod.Get, url);
        req.Headers.TryAddWithoutValidation("Accept", "application/json");
        if (headers is not null)
        {
            foreach (var (k, v) in headers)
                req.Headers.TryAddWithoutValidation(k, v);
        }

        using var resp = await _http.SendAsync(req, HttpCompletionOption.ResponseContentRead, ct);
        var body = await resp.Content.ReadAsByteArrayAsync(ct);
        return ((int)resp.StatusCode, body);
    }

    public async Task<ClientWebSocket> ConnectWebSocketAsync(
        Uri uri,
        IReadOnlyDictionary<string, string>? headers = null,
        CancellationToken ct = default)
    {
        var ws = new ClientWebSocket();
        ws.Options.KeepAliveInterval = TimeSpan.FromSeconds(25);
        ws.Options.SetRequestHeader("User-Agent", _userAgent);
        if (_acceptInvalidCerts)
        {
            ws.Options.RemoteCertificateValidationCallback = (_, _, _, _) => true;
        }
        if (headers is not null)
        {
            foreach (var (k, v) in headers)
                ws.Options.SetRequestHeader(k, v);
        }
        try
        {
            await ws.ConnectAsync(uri, ct);
            return ws;
        }
        catch
        {
            ws.Dispose();
            throw;
        }
    }

    public static async Task<string?> ReceiveTextAsync(ClientWebSocket ws, CancellationToken ct)
    {
        var buffer = new byte[16 * 1024];
        using var ms = new MemoryStream();
        while (true)
        {
            var result = await ws.ReceiveAsync(new ArraySegment<byte>(buffer), ct);
            if (result.MessageType == WebSocketMessageType.Close)
                return null;
            if (result.Count > 0)
                ms.Write(buffer, 0, result.Count);
            if (result.EndOfMessage)
                return Encoding.UTF8.GetString(ms.ToArray());
        }
    }

    public static Task SendTextAsync(ClientWebSocket ws, string text, CancellationToken ct)
    {
        var bytes = Encoding.UTF8.GetBytes(text);
        return ws.SendAsync(new ArraySegment<byte>(bytes), WebSocketMessageType.Text, endOfMessage: true, ct);
    }

    public void Dispose() => _http.Dispose();
}
