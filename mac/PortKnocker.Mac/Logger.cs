using System;
using System.IO;

namespace PortKnocker
{
    internal static class Logger
    {
        // macOS: ~/Library/Application Support/PortKnocker (LocalApplicationData maps there on .NET 8+).
        // Settings and the log live here because an app inside a .app bundle can't reliably write next to itself.
        public static readonly string AppFolder =
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "PortKnocker");
        public static readonly string LogPath = Path.Combine(AppFolder, "app.log");

        public static void File(string message)
        {
            try
            {
                Directory.CreateDirectory(AppFolder);
                System.IO.File.AppendAllText(LogPath, $"[{DateTime.Now:yyyy-MM-dd HH:mm:ss}] {message}{Environment.NewLine}");
            }
            catch { /* ignore logging errors */ }
        }
    }
}
