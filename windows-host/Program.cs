using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Net;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Text.Json;
using System.Windows.Forms;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Logging;

// Explicit, foreground-only, read-only host. No input injection or background service.
if (args.Length != 3 || !IPAddress.TryParse(args[0], out var bind) ||
    !IPAddress.TryParse(args[1], out var client) ||
    bind.AddressFamily != System.Net.Sockets.AddressFamily.InterNetwork ||
    client.AddressFamily != System.Net.Sockets.AddressFamily.InterNetwork ||
    bind.Equals(IPAddress.Any) || client.Equals(IPAddress.Any))
{
    Console.Error.WriteLine("Usage: FrameRDC.Host.exe <host LAN IPv4> <headset IPv4> <new pairing directory>");
    return 2;
}
if (!Environment.UserInteractive)
{
    Console.Error.WriteLine("Run in your signed-in interactive Windows session.");
    return 2;
}
Application.SetHighDpiMode(HighDpiMode.PerMonitorV2);
var displays = Screen.AllScreens.OrderBy(s => s.Bounds.X).ThenBy(s => s.Bounds.Y).Take(3).ToArray();
if (displays.Length == 0) { Console.Error.WriteLine("No Windows displays found."); return 2; }

// Ephemeral unique trust root and leaf. Neither private key is written to disk.
using var rootKey = RSA.Create(3072);
var rootRequest = new CertificateRequest("CN=FrameRDC session root", rootKey, HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
rootRequest.CertificateExtensions.Add(new X509BasicConstraintsExtension(true, false, 0, true));
rootRequest.CertificateExtensions.Add(new X509KeyUsageExtension(X509KeyUsageFlags.KeyCertSign | X509KeyUsageFlags.CrlSign, true));
rootRequest.CertificateExtensions.Add(new X509SubjectKeyIdentifierExtension(rootRequest.PublicKey, false));
var now = DateTimeOffset.UtcNow;
using var root = rootRequest.CreateSelfSigned(now.AddMinutes(-5), now.AddDays(2));
using var leafKey = RSA.Create(2048);
var leafRequest = new CertificateRequest("CN=framerdc-host", leafKey, HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
var san = new SubjectAlternativeNameBuilder();
san.AddDnsName("framerdc-host");
leafRequest.CertificateExtensions.Add(san.Build());
leafRequest.CertificateExtensions.Add(new X509BasicConstraintsExtension(false, false, 0, true));
leafRequest.CertificateExtensions.Add(new X509KeyUsageExtension(X509KeyUsageFlags.DigitalSignature | X509KeyUsageFlags.KeyEncipherment, true));
leafRequest.CertificateExtensions.Add(new X509EnhancedKeyUsageExtension(new OidCollection { new Oid("1.3.6.1.5.5.7.3.1") }, true));
using var leafPublic = leafRequest.Create(root, now.AddMinutes(-2), now.AddHours(24), RandomNumberGenerator.GetBytes(16));
using var leaf = leafPublic.CopyWithPrivateKey(leafKey);
var token = Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
var tokenBytes = Encoding.ASCII.GetBytes("Bearer " + token);

var builder = WebApplication.CreateBuilder(Array.Empty<string>());
builder.Logging.ClearProviders(); // Do not log request headers, pairing secrets or desktop data.
builder.WebHost.ConfigureKestrel(options =>
{
    options.AddServerHeader = false;
    options.Limits.MaxRequestBodySize = 0;
    options.Limits.MaxConcurrentConnections = 12;
    options.Limits.RequestHeadersTimeout = TimeSpan.FromSeconds(5);
    options.Listen(bind, 47991, listen => listen.UseHttps(leaf));
});
var app = builder.Build();
app.Use(async (context, next) =>
{
    if (!client.Equals(context.Connection.RemoteIpAddress)) { context.Response.StatusCode = 403; return; }
    var supplied = Encoding.ASCII.GetBytes(context.Request.Headers.Authorization.ToString());
    if (!CryptographicOperations.FixedTimeEquals(supplied, tokenBytes)) { context.Response.StatusCode = 401; return; }
    context.Response.Headers.CacheControl = "no-store";
    await next();
});
app.MapGet("/monitors", () => Results.Json(displays.Select((s, i) => new
{
    id = i, width = s.Bounds.Width, height = s.Bounds.Height
})));
using var captureGate = new SemaphoreSlim(1);
app.MapGet("/frame/{id:int}", (int id) =>
{
    if (id < 0 || id >= displays.Length) return Results.NotFound();
    if (!captureGate.Wait(0)) return Results.StatusCode(429);
    try
    {
        var bounds = displays[id].Bounds;
        // Limit transfer sizes initially; preserve aspect, not native resolution.
        var maxWidth = bounds.Width > 2.5 * bounds.Height ? 2560 : 1600;
        var width = Math.Min(maxWidth, bounds.Width);
        var height = Math.Max(1, (int)Math.Round((double)width * bounds.Height / bounds.Width));
        using var source = new Bitmap(bounds.Width, bounds.Height, PixelFormat.Format24bppRgb);
        using (var graphics = Graphics.FromImage(source))
            graphics.CopyFromScreen(bounds.Location, Point.Empty, bounds.Size, CopyPixelOperation.SourceCopy);
        using var resized = new Bitmap(width, height, PixelFormat.Format24bppRgb);
        using (var graphics = Graphics.FromImage(resized))
        {
            graphics.InterpolationMode = InterpolationMode.HighQualityBilinear;
            graphics.DrawImage(source, new Rectangle(0, 0, width, height));
        }
        using var stream = new MemoryStream();
        var codec = ImageCodecInfo.GetImageEncoders().Single(c => c.FormatID == ImageFormat.Jpeg.Guid);
        using var settings = new EncoderParameters(1);
        settings.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 75L);
        resized.Save(stream, codec, settings);
        return Results.Bytes(stream.ToArray(), "image/jpeg");
    }
    catch (Exception ex) when (ex is System.ComponentModel.Win32Exception or ArgumentException or System.Runtime.InteropServices.ExternalException)
    {
        return Results.StatusCode(503);
    }
    finally { captureGate.Release(); }
});

Directory.CreateDirectory(args[2]);
var pairing = Path.Combine(args[2], "pair.json");
try
{
    // Do not overwrite another session's pairing file.
    using (var file = new FileStream(pairing, FileMode.CreateNew, FileAccess.Write, FileShare.None))
        JsonSerializer.Serialize(file, new { url = $"https://{bind}:47991", token, ca = root.ExportCertificatePem() });
    await app.StartAsync();
    Console.WriteLine($"FrameRDC is sharing {displays.Length} monitor(s), read-only, with headset {client}.");
    Console.WriteLine("Copy pair.json privately to the headset app folder (never commit or publish it).");
    Console.WriteLine("Press Ctrl+C or close this window to stop sharing. Session expires after 24 hours.");
    using var expires = new CancellationTokenSource(TimeSpan.FromHours(24));
    await app.WaitForShutdownAsync(expires.Token);
    return 0;
}
catch (IOException)
{
    Console.Error.WriteLine("Cannot create the pairing file or bind the listener. Choose a new pairing directory and check address/port.");
    return 1;
}
finally { await app.DisposeAsync(); }
