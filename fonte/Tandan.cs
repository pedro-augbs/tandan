// Tandan: abre a ponte (escondida) e a tela em janela propria. Fechou a janela, fecha tudo.
// Compila com o csc que ja vem no Windows (C# 5). Veja montar.ps1.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Net;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Tandan")]
[assembly: AssemblyProduct("Tandan")]
[assembly: AssemblyDescription("Luz musical para o grandMA2")]
[assembly: AssemblyVersion("1.0.0.0")]

static class Programa
{
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int c);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);

    // Grupo de processos: se o Tandan cair, o Windows fecha a ponte junto.
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateJobObject(IntPtr a, string n);
    [DllImport("kernel32.dll")] static extern bool AssignProcessToJobObject(IntPtr j, IntPtr p);
    [DllImport("kernel32.dll")] static extern bool SetInformationJobObject(IntPtr j, int t, ref Limites i, int n);
    [StructLayout(LayoutKind.Sequential)]
    struct Limites
    {
        public long a, b; public uint Flags; public UIntPtr c, d; public uint e; public UIntPtr f; public uint g, h;
        public ulong i, j, k, l, m, n; public UIntPtr o, p, q, r;
    }

    static int web = 8787, ma = 30000;
    static bool treino;
    static string dados, videos, salvos, pasta;
    static IntPtr grupo;
    static readonly List<Process> filhos = new List<Process>();

    static void Aviso(string t) { MessageBox.Show(t, "Tandan", MessageBoxButtons.OK, MessageBoxIcon.Information); }

    static string Titulo(IntPtr h) { var s = new StringBuilder(200); GetWindowText(h, s, 200); return s.ToString(); }

    static List<IntPtr> Janelas()
    {
        var l = new List<IntPtr>();
        EnumWindows(delegate(IntPtr h, IntPtr x)
        {
            if (!IsWindowVisible(h)) return true;
            var c = new StringBuilder(100); GetClassName(h, c, 100);
            if (c.ToString().StartsWith("Chrome_WidgetWin") && Titulo(h) == "Tandan") l.Add(h);
            return true;
        }, IntPtr.Zero);
        return l;
    }

    static string Pede(string cam)
    {
        try
        {
            var r = (HttpWebRequest)WebRequest.Create("http://localhost:" + web + cam);
            r.Timeout = 2500; r.Proxy = null;
            using (var s = r.GetResponse()) using (var t = new StreamReader(s.GetResponseStream())) return t.ReadToEnd();
        }
        catch { return null; }
    }

    static Process Liga(string arq, string args)
    {
        var i = new ProcessStartInfo("powershell.exe", "-NoProfile -ExecutionPolicy Bypass -File \"" + Path.Combine(pasta, arq) + "\" " + args);
        i.UseShellExecute = false; i.CreateNoWindow = true; i.WorkingDirectory = pasta;
        var p = Process.Start(i);
        AssignProcessToJobObject(grupo, p.Handle);
        filhos.Add(p);
        return p;
    }

    static Process Ponte()
    {
        var a = "-SemNavegador -Aplicativo -PortaWeb " + web + " -PortaMA " + ma + " -PastaDados \"" + dados + "\"";
        if (ma == 30000) a += " -Plugin -VersaoMA 3.9.63";
        if (videos != null) a += " -PastaVideos \"" + videos + "\"";
        if (salvos != null) a += " -PastaSalvos \"" + salvos + "\"";
        return Liga("ponte.ps1", a);
    }

    static bool Espera(Process p)
    {
        for (int i = 0; i < 80; i++)
        {
            if (Pede("/estado") != null) return !p.HasExited;
            if (p.HasExited) return false;
            Thread.Sleep(250);
        }
        return false;
    }

    static string Caminho(string exe)
    {
        foreach (var raiz in new[] { Registry.CurrentUser, Registry.LocalMachine })
            using (var k = raiz.OpenSubKey(@"SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\" + exe))
            {
                var v = k == null ? null : k.GetValue(null) as string;
                if (v != null && File.Exists(v.Trim('"'))) return v.Trim('"');
            }
        return null;
    }

    // Usa o mesmo navegador de sempre: os audios e as cores antigas ficam guardados nele.
    static string Navegador()
    {
        string padrao = "";
        using (var k = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\Shell\Associations\UrlAssociations\http\UserChoice"))
            if (k != null) padrao = "" + k.GetValue("ProgId");
        string edge = Caminho("msedge.exe"), chrome = Caminho("chrome.exe");
        return padrao.StartsWith("Chrome") ? (chrome ?? edge) : (edge ?? chrome);
    }

    static void Desliga()
    {
        foreach (var p in filhos) try { if (!p.HasExited) p.Kill(); } catch { }
    }

    [STAThread]
    static void Main(string[] args)
    {
        Application.EnableVisualStyles();
        string casa = Path.GetDirectoryName(Application.ExecutablePath);
        pasta = Path.Combine(casa, "app"); dados = Path.Combine(casa, "dados");
        foreach (var a in args)
        {
            if (a == "/treino") { treino = true; ma = 30100; }
            else if (a.StartsWith("/web:")) web = int.Parse(a.Substring(5));
            else if (a.StartsWith("/ma:")) ma = int.Parse(a.Substring(4));
            else if (a.StartsWith("/dados:")) dados = a.Substring(7);
            else if (a.StartsWith("/videos:")) videos = a.Substring(8);
            else if (a.StartsWith("/salvos:")) salvos = a.Substring(8);
        }
        bool novo;
        using (var m = new Mutex(true, "Tandan_" + web, out novo))
        {
            if (!novo)
            {
                var j = Janelas();
                if (j.Count > 0) { if (IsIconic(j[0])) ShowWindow(j[0], 9); SetForegroundWindow(j[0]); }
                else Aviso("O Tandan já está abrindo. Espere alguns segundos.");
                return;
            }
            if (!File.Exists(Path.Combine(pasta, "ponte.ps1"))) { Aviso("Faltam arquivos do programa. Instale o Tandan de novo: suas músicas não são apagadas."); return; }
            if (Pede("/estado") != null) { Aviso("O Tandan já está aberto em outra janela (a antiga, com a janela preta). Feche a antiga e abra de novo."); return; }
            grupo = CreateJobObject(IntPtr.Zero, null);
            var l = new Limites(); l.Flags = 0x2000;
            SetInformationJobObject(grupo, 9, ref l, Marshal.SizeOf(typeof(Limites)));
            try { Roda(); }
            catch (Exception e) { Aviso("O Tandan não conseguiu abrir.\n\n" + e.Message); }
            finally { Desliga(); }
        }
    }

    static void Roda()
    {
        if (treino) Liga("simulador.ps1", "-Porta " + ma);
        var p = Ponte();
        if (!Espera(p)) { Aviso("O Tandan não conseguiu abrir. Reinicie o computador e tente de novo."); return; }
        string url = "http://localhost:" + web + "/", nav = Navegador();
        var antes = Janelas(); IntPtr janela = IntPtr.Zero;
        if (nav != null)
        {
            Process.Start(new ProcessStartInfo(nav, "--app=" + url) { UseShellExecute = false });
            for (int i = 0; i < 160 && janela == IntPtr.Zero; i++)
            {
                Thread.Sleep(250);
                foreach (var h in Janelas()) if (!antes.Contains(h)) { janela = h; break; }
            }
        }
        Form reserva = null;
        if (janela == IntPtr.Zero)
        {
            // Sem Edge nem Chrome: abre no navegador que tiver, e esta janelinha segura o programa aberto.
            if (nav == null) Process.Start(url);
            reserva = new Form { Text = "Tandan aberto", ClientSize = new Size(380, 110), FormBorderStyle = FormBorderStyle.FixedSingle, MaximizeBox = false, StartPosition = FormStartPosition.CenterScreen };
            reserva.Controls.Add(new Label { Text = "O Tandan está aberto no navegador, em\n" + url + "\n\nPara sair, feche esta janela.", Dock = DockStyle.Fill, TextAlign = ContentAlignment.MiddleCenter, Font = new Font("Segoe UI", 10) });
            reserva.Show();
        }
        int quedas = 0;
        while (reserva != null ? reserva.Visible : IsWindow(janela))
        {
            Application.DoEvents();
            Thread.Sleep(reserva != null ? 50 : 300);
            if (!p.HasExited) continue;
            // 42 = trocou de versao. Outro numero = caiu: levanta de novo, ate 5 vezes.
            if (p.ExitCode != 42 && ++quedas > 5) { Aviso("A parte do Tandan que fala com o MA2 parou. A luz ficou como estava. Feche o Tandan e abra de novo."); return; }
            filhos.Remove(p); p = Ponte(); Espera(p);
        }
        Thread.Sleep(1200); // da tempo do ultimo salvamento chegar
    }
}
