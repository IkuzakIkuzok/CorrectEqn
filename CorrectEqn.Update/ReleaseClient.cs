using System;
using System.IO;
using System.Net;
using System.Text;
using System.Threading;

namespace CorrectEqn.Update;

public static class ReleaseClient
{
    public static ReleaseInfo GetLatest(Version currentVersion) => ReleaseFeed.Parse(Encoding.UTF8.GetString(Get(ReleaseFeed.LatestReleaseUri, currentVersion, true, 1024 * 1024)));
    public static byte[] Download(ReleaseInfo release, Version currentVersion) => Get(release.PackageUri, currentVersion, false, 50 * 1024 * 1024);

    private static byte[] Get(Uri uri, Version currentVersion, bool api, int limit)
    {
        try
        {
            EnableTls12();
            // Follow redirects explicitly so no redirected request can use HTTP.
            for (var redirects = 0; redirects <= 10; redirects++)
            {
                if (uri.Scheme != Uri.UriSchemeHttps) throw new WebException("Only HTTPS update requests are allowed.");
                var request = (HttpWebRequest)WebRequest.Create(uri);
                request.Proxy = WebRequest.DefaultWebProxy;
                request.Timeout = 15000;
                request.ReadWriteTimeout = 15000;
                request.UserAgent = "CorrectEqn/" + currentVersion.ToString(3);
                if (api) request.Accept = "application/vnd.github+json";
                request.AllowAutoRedirect = false;
                using var timeout = new Timer(_ => request.Abort(), null, 15000, Timeout.Infinite);
                using var response = (HttpWebResponse)request.GetResponse();
                var status = (int)response.StatusCode;
                if (status is 301 or 302 or 303 or 307 or 308)
                {
                    uri = new Uri(uri, response.Headers[HttpResponseHeader.Location]);
                    continue;
                }
                if (status is < 200 or >= 300) throw new WebException($"HTTP status {status}.");
                if (response.ContentLength > limit) throw new IOException("The response exceeds the size limit.");
                using var input = response.GetResponseStream();
                using var output = new MemoryStream();
                var buffer = new byte[8192];
                int count;
                while ((count = input.Read(buffer, 0, buffer.Length)) != 0)
                {
                    if (output.Length + count > limit) throw new IOException("The response exceeds the size limit.");
                    output.Write(buffer, 0, count);
                }
                return output.ToArray();
            }
            throw new WebException("Too many release download redirects.");
        }
        catch (Exception ex) { throw new UpdateException("The release request failed: " + Innermost(ex).Message, ex); }
    }

    // Inside Word, the add-in's AppDomain can default to SSL 3.0 / TLS 1.0, which GitHub refuses. Add TLS 1.2 unless
    // the protocols are left to the OS. ServicePointManager is per AppDomain, so Word and other add-ins are unaffected.
    private static void EnableTls12()
    {
        var protocols = ServicePointManager.SecurityProtocol;
        if (protocols != SecurityProtocolType.SystemDefault && (protocols & SecurityProtocolType.Tls12) == 0)
            ServicePointManager.SecurityProtocol = protocols | SecurityProtocolType.Tls12;
    }

    private static Exception Innermost(Exception exception)
    {
        while (exception.InnerException != null) exception = exception.InnerException;
        return exception;
    }
}
