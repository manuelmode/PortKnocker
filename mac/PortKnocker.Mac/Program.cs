using Avalonia;

namespace PortKnocker
{
    internal static class Program
    {
        [STAThread]
        public static void Main(string[] args)
        {
            try { Directory.CreateDirectory(Logger.AppFolder); } catch { /* ignore */ }

            AppDomain.CurrentDomain.UnhandledException += (_, e) =>
                Logger.File($"[DOMAIN-EXCEPTION] {e.ExceptionObject}");
            TaskScheduler.UnobservedTaskException += (_, e) =>
            {
                Logger.File($"[TASK-EXCEPTION] {e.Exception}");
                e.SetObserved();
            };

            BuildAvaloniaApp().StartWithClassicDesktopLifetime(args);
        }

        public static AppBuilder BuildAvaloniaApp() =>
            AppBuilder.Configure<App>()
                .UsePlatformDetect()
                .WithInterFont()
                .LogToTrace();
    }
}
