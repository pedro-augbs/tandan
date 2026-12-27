// Instalador do Tandan. Poe o programa em %USERPROFILE%\Tandan. Nunca apaga nem troca musicas que ja estao la.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Net;
using System.Reflection;
using System.Text.RegularExpressions;
using System.Windows.Forms;

[assembly: AssemblyTitle("Instalar Tandan")]
[assembly: AssemblyProduct("Tandan")]
[assembly: AssemblyVersion("1.0.0.0")]

class Achado
{
    public string Pasta; public DateTime Quando; public int Musicas;
    public override string ToString() { return Musicas + (Musicas == 1 ? " música" : " músicas") + ", mexido em " + Quando.ToString("dd/MM/yyyy HH:mm") + "  -  " + Pasta; }
}

static class Instalar
{
    static readonly string Lar = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
    static readonly string Docs = Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);

    static void Solta(string nome, string destino)
    {
        using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream(nome))
        {
            if (s == null) throw new Exception("Falta " + nome + " no instalador.");
            string tmp = destino + ".novo";
            using (var f = File.Create(tmp)) s.CopyTo(f);
            if (File.Exists(destino)) File.Delete(destino);
            File.Move(tmp, destino);
        }
    }

    static bool Aberto()
    {
        try
        {
            var r = (HttpWebRequest)WebRequest.Create("http://localhost:8787/estado"); r.Timeout = 1500; r.Proxy = null;
            using (r.GetResponse()) return true;
        }
        catch { return false; }
    }

    static void Procura(string dir, int fundo, List<Achado> l)
    {
        try
        {
            string d = Path.Combine(dir, "dados.json");
            if (File.Exists(d) && File.Exists(Path.Combine(dir, "ponte.ps1")))
                l.Add(new Achado { Pasta = dir, Quando = File.GetLastWriteTime(d), Musicas = Regex.Matches(File.ReadAllText(d), "\"exec\":").Count });
            if (fundo > 0) foreach (var s in Directory.GetDirectories(dir))
                if (Path.GetFileName(s).IndexOf("backup", StringComparison.OrdinalIgnoreCase) < 0) Procura(s, fundo - 1, l);
        }
        catch { }
    }

    static List<Achado> Antigos()
    {
        var l = new List<Achado>();
        foreach (var d in new[] { Path.Combine(Lar, "Downloads"), Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), Docs }) Procura(d, 4, l);
        l.Sort(delegate(Achado a, Achado b) { return b.Quando.CompareTo(a.Quando); });
        return l;
    }

    static void Atalho(string onde, string nome, string exe, string args, string icone)
    {
        dynamic w = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
        dynamic a = w.CreateShortcut(Path.Combine(onde, nome + ".lnk"));
        a.TargetPath = exe; a.Arguments = args; a.WorkingDirectory = Path.GetDirectoryName(exe); a.IconLocation = icone; a.Save();
    }

    public static void Faz(string destino, string de, bool atalhos)
    {
        string app = Path.Combine(destino, "app"), dados = Path.Combine(destino, "dados"), exe = Path.Combine(destino, "Tandan.exe");
        Directory.CreateDirectory(app); Directory.CreateDirectory(dados);
        // Musicas: so entram se ainda nao houver nenhuma aqui. A pasta antiga fica como esta.
        string meu = Path.Combine(dados, "dados.json");
        if (de != null && !File.Exists(meu)) File.Copy(Path.Combine(de, "dados.json"), meu);
        foreach (var n in new[] { "index.html", "ponte.ps1", "simulador.ps1", "versao.json" }) Solta(n, Path.Combine(app, n));
        Solta("tandan.ico", Path.Combine(app, "tandan.ico"));
        Solta("LEIA-ME.txt", Path.Combine(destino, "LEIA-ME.txt"));
        Solta("Tandan.exe", exe);
        if (!atalhos) return;
        // Copias do tempo do Luz Facil: aparecem na tela Copias. As antigas ficam onde estao.
        string velhas = Path.Combine(Docs, "Luz Facil"), novas = Path.Combine(Docs, "Tandan");
        if (Directory.Exists(velhas))
        {
            Directory.CreateDirectory(novas);
            foreach (var f in Directory.GetFiles(velhas, "*.json"))
            {
                string alvo = Path.Combine(novas, Path.GetFileName(f));
                if (!File.Exists(alvo)) File.Copy(f, alvo);
            }
        }
        string ico = Path.Combine(app, "tandan.ico");
        string menu = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "Tandan");
        Directory.CreateDirectory(menu);
        Atalho(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "Tandan", exe, "", ico);
        Atalho(menu, "Tandan", exe, "", ico);
        Atalho(menu, "Tandan - treinar no simulador", exe, "/treino", ico);
    }

    [STAThread]
    static int Main(string[] args)
    {
        string destino = Path.Combine(Lar, "Tandan"), de = null; bool quieto = false, atalhos = true;
        foreach (var a in args)
        {
            if (a == "/quieto") quieto = true;
            else if (a == "/sematalhos") atalhos = false;
            else if (a.StartsWith("/destino:")) destino = a.Substring(9);
            else if (a.StartsWith("/de:")) de = a.Substring(4);
        }
        if (quieto)
        {
            try { if (atalhos && Aberto()) throw new Exception("O Tandan esta aberto."); Faz(destino, de, atalhos); return 0; }
            catch (Exception e) { File.WriteAllText(Path.Combine(Path.GetTempPath(), "tandan-instalar.txt"), e.ToString()); return 1; }
        }
        Application.EnableVisualStyles();
        bool tem = File.Exists(Path.Combine(destino, @"dados\dados.json"));
        var velhos = tem ? new List<Achado>() : Antigos();
        var f = new Form { Text = "Instalar Tandan", ClientSize = new Size(640, velhos.Count > 0 ? 350 : 190), FormBorderStyle = FormBorderStyle.FixedDialog, MaximizeBox = false, StartPosition = FormStartPosition.CenterScreen, BackColor = Color.FromArgb(27, 24, 25), ForeColor = Color.FromArgb(246, 241, 236), Font = new Font("Segoe UI", 10), Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath) };
        f.Controls.Add(new Label { Text = "Tandan", Font = new Font("Segoe UI", 20, FontStyle.Bold), AutoSize = true, Location = new Point(20, 14) });
        string texto = tem ? "O Tandan já está neste computador. Vou trocar só o programa: suas músicas, cores e posições continuam."
            : velhos.Count > 0 ? "Achei músicas neste computador. Escolha a pasta que era usada AQUI: ela tem as cores e posições acertadas para este PC. Nada é apagado de lá."
            : "Vou instalar o programa neste computador. Suas músicas você traz depois, em Importar.";
        f.Controls.Add(new Label { Text = texto, Location = new Point(24, 62), Size = new Size(592, 62) });
        var lista = new ListBox { Location = new Point(24, 128), Size = new Size(592, 150), HorizontalScrollbar = true, BackColor = Color.FromArgb(39, 35, 36), ForeColor = f.ForeColor, BorderStyle = BorderStyle.FixedSingle };
        if (velhos.Count > 0)
        {
            foreach (var v in velhos) lista.Items.Add(v);
            lista.Items.Add("Começar sem músicas"); lista.SelectedIndex = 0; f.Controls.Add(lista);
        }
        var b = new Button { Text = tem ? "Atualizar" : "Instalar", Size = new Size(130, 40), Location = new Point(486, f.ClientSize.Height - 56), FlatStyle = FlatStyle.Flat, BackColor = Color.FromArgb(243, 201, 105), ForeColor = Color.FromArgb(27, 24, 25) };
        f.Controls.Add(b); f.AcceptButton = b;
        b.Click += delegate
        {
            if (Aberto()) { MessageBox.Show("O Tandan está aberto. Feche ele e clique de novo.", "Tandan"); return; }
            var v = lista.SelectedItem as Achado;
            try
            {
                Faz(destino, v == null ? null : v.Pasta, true);
                MessageBox.Show("Pronto. O Tandan está na área de trabalho.", "Tandan");
                Process.Start(Path.Combine(destino, "Tandan.exe")); f.Close();
            }
            catch (Exception e) { MessageBox.Show("Não consegui instalar.\n\n" + e.Message, "Tandan"); }
        };
        Application.Run(f);
        return 0;
    }
}
