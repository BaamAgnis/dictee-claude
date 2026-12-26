/* 2>nul
@echo off
rem ==========================================================================
rem  DicteeClaude.cmd - double-clique dessus, c'est tout.
rem  Ce fichier contient un petit programme (le code C# plus bas). Il est
rem  fabrique sur ton PC par le compilateur deja fourni avec Windows, range
rem  dans %LOCALAPPDATA%\DicteeClaude, puis lance. Rien n'est telecharge.
rem ==========================================================================
cls
setlocal
set "NET=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319"
set "DOSSIER=%LOCALAPPDATA%\DicteeClaude"
if not exist "%NET%\csc.exe" (
  echo Compilateur Windows introuvable : %NET%\csc.exe
  pause
  exit /b 1
)
if not exist "%DOSSIER%" mkdir "%DOSSIER%"
taskkill /f /im DicteeClaude.exe >nul 2>nul
ping -n 2 127.0.0.1 >nul
echo Preparation de Dictee Claude...
"%NET%\csc.exe" /nologo /codepage:65001 /target:winexe /platform:x64 /out:"%DOSSIER%\DicteeClaude.exe" /r:System.dll /r:System.Drawing.dll /r:System.Windows.Forms.dll /r:"%NET%\WPF\UIAutomationClient.dll" /r:"%NET%\WPF\UIAutomationTypes.dll" /r:"%NET%\WPF\WindowsBase.dll" "%~f0"
if errorlevel 1 (
  echo.
  echo La preparation a echoue. Envoie une capture de cette fenetre a Claude.
  pause
  exit /b 1
)
start "" "%DOSSIER%\DicteeClaude.exe"
exit /b 0
*/
// 1er appui : Claude au premier plan, dictée lancée (Ctrl+D = le bouton micro de Claude).
// 2e appui  : dictée arrêtée, prompt envoyé quand le texte est stable.
// F9 reste enfoncée pendant la dictée : associée à "Push to Mute" dans Discord.
using System;
using System.Diagnostics;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Automation;
using System.Windows.Forms;
using Microsoft.Win32;

static class Reglages
{
    public const string Claude = "claude";      // nom du programme Claude Desktop
    public const int StableMs = 400;            // le texte ne bouge plus depuis... => envoi
    public const int StableMaxMs = 1200;        // ...ou jusqu'à ce temps si la transcription est lente
    public const int AttenteMaxMs = 8000;       // au-delà, on n'envoie rien
    public const int DureeMaxMs = 600000;       // arrêt de sécurité au bout de 10 min
    // Touche maintenue pendant la dictée, à associer à "Push to Mute" dans Discord.
    // Code virtuel et code matériel de F9 (F8 = 0x77/0x42, F10 = 0x79/0x44).
    public const ushort MuetVk = 0x78, MuetScan = 0x43;
    public const int FinPhraseMs = 350;         // on écoute encore ce temps après le 2e appui (dernier mot)
    public const int MuetApresMs = 250;         // puis on reste muet dans Discord encore ce temps
    // PRUDENCE ANTI-TRICHE : tant qu'un de ces programmes tourne, l'outil est en pause
    // complète (bouton non écouté, aucune touche simulée).
    // Pour ajouter un jeu : son nom dans le Gestionnaire des tâches, sans ".exe".
    public static readonly string[] Jeux =
        { "cs2", "VALORANT", "VALORANT-Win64-Shipping", "League of Legends", "deadlock",
          "RobloxPlayerBeta", "Overwatch", "FACEIT", "faceitclient",
          "EasyAntiCheat", "EasyAntiCheat_EOS", "BEService", "BEService_x64" };
}

// ------------------------------------------------------------ ICÔNE + BOUTON --
class Appli : ApplicationContext
{
    const string CleRun = @"Software\Microsoft\Windows\CurrentVersion\Run";
    const string CleApp = @"Software\DicteeClaude";
    readonly NotifyIcon icone = new NotifyIcon();
    readonly Bulle bulle = new Bulle();
    readonly System.Windows.Forms.Timer veille = new System.Windows.Forms.Timer();
    readonly Ecoute ecoute;
    readonly MenuItem choisir = new MenuItem();
    readonly Dictee dictee;
    bool enPause;
    bool enChoix;
    int choix;                                  // 0 = rien, 1..3 = bouton de souris, >= 1000 = touche (1000 + code)

    [STAThread]
    static void Main()
    {
        bool premier;
        using (Mutex m = new Mutex(true, "DicteeClaude_instance", out premier))
        {
            if (!premier) return;
            Application.EnableVisualStyles();
            Application.Run(new Appli());
        }
    }

    Appli()
    {
        IntPtr h = bulle.Handle;                // crée la fenêtre sur ce fil
        dictee = new Dictee(Info);
        using (RegistryKey k = Registry.CurrentUser.CreateSubKey(CleApp))
            choix = Convert.ToInt32(k.GetValue("Choix", 0));
        choisir.Click += delegate { Choisir(); };
        MenuItem auto = new MenuItem("Lancer au démarrage de Windows");
        using (RegistryKey k = Registry.CurrentUser.CreateSubKey(CleRun))
            auto.Checked = k.GetValue("DicteeClaude") != null;
        auto.Click += delegate
        {
            auto.Checked = !auto.Checked;
            using (RegistryKey k = Registry.CurrentUser.CreateSubKey(CleRun))
                if (auto.Checked) k.SetValue("DicteeClaude", "\"" + Application.ExecutablePath + "\"");
                else k.DeleteValue("DicteeClaude", false);
        };
        MenuItem discord = new MenuItem("Couper Discord pendant la dictée (F9)");
        using (RegistryKey k = Registry.CurrentUser.CreateSubKey(CleApp))
            discord.Checked = Convert.ToInt32(k.GetValue("CouperDiscord", 1)) == 1;
        dictee.CouperDiscord = discord.Checked;
        discord.Click += delegate
        {
            discord.Checked = !discord.Checked;
            dictee.CouperDiscord = discord.Checked;
            using (RegistryKey k = Registry.CurrentUser.CreateSubKey(CleApp))
                k.SetValue("CouperDiscord", discord.Checked ? 1 : 0);
        };
        MenuItem quitter = new MenuItem("Quitter");
        quitter.Click += delegate { ExitThread(); };

        icone.Icon = SystemIcons.Application;
        icone.Text = "Dictée Claude";
        icone.ContextMenu = new ContextMenu(new MenuItem[] { choisir,
            new MenuItem("-"), discord, auto, new MenuItem("-"), quitter });
        icone.Visible = true;

        ecoute = new Ecoute(delegate(int c) { if (!enChoix && c == choix) dictee.Basculer(c); });
        Appliquer();
        Surveiller();
        veille.Interval = 3000;
        veille.Tick += delegate { Surveiller(); };
        veille.Start();
        if (choix != 0) Info("Dictée Claude est prête (" + Noms.De(choix) + ")", 3000);
        else
        {   // premier lancement : on demande tout de suite quel bouton utiliser
            System.Windows.Forms.Timer t = new System.Windows.Forms.Timer();
            t.Interval = 300;
            t.Tick += delegate { t.Dispose(); Choisir(); };
            t.Start();
        }
    }

    void Choisir()
    {
        if (enChoix) return;
        enChoix = true;
        dictee.Annuler();
        ecoute.Arreter();
        try
        {
            using (FenetreChoix f = new FenetreChoix())
                if (f.ShowDialog() == DialogResult.OK)
                {
                    choix = f.Choix;
                    using (RegistryKey k = Registry.CurrentUser.CreateSubKey(CleApp)) k.SetValue("Choix", choix);
                }
        }
        finally { enChoix = false; }
        if (Appliquer() && choix != 0) Info("C'est réglé : " + Noms.De(choix), 3000);
    }

    // N'écoute que le bouton ou la touche choisis.
    bool Appliquer()
    {
        choisir.Text = "Choisir le bouton... (actuel : " + Noms.De(choix) + ")";
        ecoute.Arreter();
        if (enPause || enChoix || ecoute.Demarrer(choix)) return true;
        Info(Noms.De(choix) + " est déjà prise par un autre programme : choisis-en une autre.", 6000);
        return false;
    }

    void Surveiller()
    {
        bool jeu = false; string lequel = "";
        foreach (string nom in Reglages.Jeux)
        {
            Process[] ps = Process.GetProcessesByName(nom);
            if (ps.Length > 0) { jeu = true; lequel = nom; }
            foreach (Process p in ps) p.Dispose();
        }
        if (jeu == enPause) return;
        enPause = jeu;
        Journal.Noter(jeu ? "pause : " + lequel : "fin de pause");
        Appliquer();
        if (jeu) dictee.Annuler();
        icone.Text = jeu ? "Dictée Claude (en pause : " + lequel + ")" : "Dictée Claude";
    }

    void Info(string texte, int duree)
    {
        Journal.Noter("bulle : " + texte);
        try { bulle.BeginInvoke((MethodInvoker)delegate { bulle.Montrer(texte, duree); }); }
        catch (InvalidOperationException) { }
    }

    protected override void ExitThreadCore()
    {
        ecoute.Arreter();
        dictee.Annuler();
        icone.Visible = false;
        base.ExitThreadCore();
    }
}

// ----------------------------------------------------------- BOUTON / TOUCHE ----
static class Noms
{
    public static string De(int c)
    {
        if (c == 0) return "aucun";
        if (c == 1) return "bouton latéral arrière";
        if (c == 2) return "bouton latéral avant";
        if (c == 3) return "clic molette";
        return "touche " + (Keys)(c - 1000);
    }
}

// Souris : écoute passive ("Raw Input"), rien n'est intercepté ; le bouton garde sa fonction.
// Clavier : raccourci global standard de Windows ; les autres touches ne sont jamais vues.
class Ecoute : NativeWindow
{
    readonly Action<int> appui;
    int touche;
    public Ecoute(Action<int> appui) { this.appui = appui; CreateHandle(new CreateParams()); }

    public bool Demarrer(int choix)
    {
        if (choix == 0) return true;
        if (choix < 1000) { Souris(true); return true; }
        touche = choix;
        uint vk = (uint)(choix - 1000);
        if (!Win.RegisterHotKey(Handle, 1, 0x4000, vk)) return false;
        // 2e appui : Ctrl droit est alors maintenu par la dictée. (Ctrl+Pause = code 3)
        Win.RegisterHotKey(Handle, 2, 0x4002, vk == 0x13 ? 3u : vk);
        return true;
    }

    public void Arreter()
    {
        Win.UnregisterHotKey(Handle, 1); Win.UnregisterHotKey(Handle, 2);
        Souris(false);
    }

    void Souris(bool oui)
    {
        Win.RAWINPUTDEVICE[] d = new Win.RAWINPUTDEVICE[1];
        d[0].page = 1; d[0].usage = 2;                         // souris
        d[0].flags = oui ? 0x100u : 1u;                        // en arrière-plan / arrêt
        d[0].cible = oui ? Handle : IntPtr.Zero;
        Win.RegisterRawInputDevices(d, 1, Marshal.SizeOf(typeof(Win.RAWINPUTDEVICE)));
    }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == 0x312) appui(touche);                     // WM_HOTKEY
        else if (m.Msg == 0xFF)                                // WM_INPUT
        {
            byte[] t = new byte[128]; uint n = 128;
            int lu = Win.GetRawInputData(m.LParam, 0x10000003, t, ref n, 24);
            if (lu >= 32 && BitConverter.ToUInt32(t, 0) == 0)
            {
                int b = BitConverter.ToUInt16(t, 28);
                if ((b & 0x40) != 0) appui(1);                 // arrière
                if ((b & 0x100) != 0) appui(2);                // avant
                if ((b & 0x10) != 0) appui(3);                 // clic molette
            }
        }
        base.WndProc(ref m);
    }
}

// Fenêtre "appuie sur le bouton de ton choix".
class FenetreChoix : Form
{
    public int Choix;
    readonly Label recu = new Label();
    readonly Button ok = new Button();

    public FenetreChoix()
    {
        Text = "Dictée Claude - choix du bouton";
        Font = new Font("Segoe UI", 10f);
        AutoScaleMode = AutoScaleMode.Font;
        ClientSize = new Size(470, 250);
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false; MinimizeBox = false; TopMost = true; KeyPreview = true;
        StartPosition = FormStartPosition.CenterScreen;

        Label consigne = new Label();
        consigne.SetBounds(20, 18, 430, 48);
        consigne.Text = "Place la souris sur cette fenêtre, puis appuie sur le bouton (ou la touche) à utiliser pour la dictée.";
        recu.SetBounds(20, 74, 430, 34);
        recu.Font = new Font("Segoe UI", 14f, FontStyle.Bold);
        recu.Text = "En attente...";
        Label aide = new Label();
        aide.SetBounds(20, 116, 430, 74);
        aide.ForeColor = SystemColors.GrayText;
        aide.Text = "Rien ne se passe ? Ta souris garde ce bouton pour elle (c'est le cas du bouton du pouce des Logitech G502). "
            + "Il faut d'abord lui attribuer une touche, par exemple F9, dans l'outil Logitech.";
        ok.Text = "Utiliser"; ok.Enabled = false; ok.SetBounds(240, 202, 100, 32);
        ok.Click += delegate { DialogResult = DialogResult.OK; };
        Button non = new Button();
        non.Text = "Annuler"; non.SetBounds(350, 202, 100, 32);
        non.Click += delegate { DialogResult = DialogResult.Cancel; };
        Controls.AddRange(new Control[] { consigne, recu, aide, ok, non });
        foreach (Control c in Controls) c.MouseDown += Clic;
        MouseDown += Clic;
    }

    void Clic(object o, MouseEventArgs e)
    {
        if (e.Button == MouseButtons.XButton1) Retenir(1);
        else if (e.Button == MouseButtons.XButton2) Retenir(2);
        else if (e.Button == MouseButtons.Middle) Retenir(3);
    }

    void Retenir(int c)
    {
        Choix = c; ok.Enabled = true;
        recu.Text = "Reçu : " + Noms.De(c);
    }

    protected override bool ProcessCmdKey(ref Message m, Keys touche)
    {
        Keys k = touche & Keys.KeyCode;
        if (k == Keys.Escape) { DialogResult = DialogResult.Cancel; return true; }
        // Seulement des touches qui ne servent pas à écrire.
        bool permise = (k >= Keys.F1 && k <= Keys.F24) || k == Keys.Pause || k == Keys.Scroll
            || k == Keys.Insert || (k >= Keys.BrowserBack && k <= Keys.LaunchApplication2);
        if (permise && (touche & Keys.Modifiers) == 0) { Retenir(1000 + (int)k); return true; }
        if (k == Keys.Tab || k == Keys.Enter || k == Keys.Space) return base.ProcessCmdKey(ref m, touche);
        if (k != Keys.ControlKey && k != Keys.ShiftKey && k != Keys.Menu)
            recu.Text = "Touche non utilisable : essaie F1 à F24.";
        return true;
    }
}

// ------------------------------------------------------------------ JOURNAL ----
// Étapes techniques seulement : jamais le texte dicté, juste sa longueur.
static class Journal
{
    static readonly object verrou = new object();
    static readonly string fichier = System.IO.Path.Combine(
        System.IO.Path.GetDirectoryName(Application.ExecutablePath), "journal.txt");

    public static void Noter(string ligne)
    {
        lock (verrou)
            try
            {
                System.IO.FileInfo f = new System.IO.FileInfo(fichier);
                if (f.Exists && f.Length > 200000) f.Delete();
                System.IO.File.AppendAllText(fichier,
                    DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff") + "  " + ligne + "\r\n", Encoding.UTF8);
            }
            catch (Exception) { }
    }
}

// ------------------------------------------------------------------- DICTÉE ----
class Dictee
{
    readonly Action<string, int> info;
    readonly AutoResetEvent appui = new AutoResetEvent(false);
    int occupe;                                 // 1 pendant tout un cycle dictée + envoi
    volatile bool enDictee, annule;
    public volatile bool CouperDiscord = true;  // option du menu
    Stopwatch depuisArret;                      // lancé au 2e appui
    volatile bool muet;                         // la touche de Discord est enfoncée

    public Dictee(Action<string, int> info) { this.info = info; }

    public void Basculer(int bouton)
    {
        Journal.Noter("appui : " + Noms.De(bouton));
        if (Interlocked.CompareExchange(ref occupe, 1, 0) == 0)
        {
            appui.Reset(); annule = false; depuisArret = null;
            Thread t = new Thread(Cycle);
            t.IsBackground = true;
            t.SetApartmentState(ApartmentState.MTA);
            t.Start();
        }
        else if (enDictee) appui.Set();         // 2e appui ; ignoré pendant l'envoi
    }

    public void Annuler()
    {
        if (enDictee)
        {
            annule = true; appui.Set();
            for (int i = 0; i < 40 && enDictee; i++) Thread.Sleep(50);
        }
        RendreDiscord();
    }

    void Cycle()
    {
        try { Dicter(); }
        catch (Exception e) { info("Erreur : " + e.Message, 6000); }
        finally
        {
            // Envoi très rapide : on termine quand même le délai avant de rétablir le micro.
            if (muet && !annule && depuisArret != null)
                Thread.Sleep((int)Math.Max(0, Reglages.MuetApresMs - depuisArret.ElapsedMilliseconds));
            RendreDiscord(); enDictee = false; Interlocked.Exchange(ref occupe, 0);
        }
    }

    void Dicter()
    {
        Stopwatch t = Stopwatch.StartNew();
        if (!Fenetre.Activer()) { info("Claude Desktop n'est pas ouvert.", 3000); return; }
        if (!Champ.Viser()) { info("Champ introuvable : clique dedans puis réessaie.", 4000); return; }
        string avant = Champ.Lire();
        if (Micros.EstCoupe()) { info("Ton micro est coupé : réactive-le puis réessaie.", 5000); return; }
        bool limite = true;
        enDictee = true;
        try
        {
            if (CouperDiscord) { muet = true; Win.Touche(Reglages.MuetVk, Reglages.MuetScan, false, true); }
            CtrlD();
            info("● Dictée Claude", 0);
            Journal.Noter("Ctrl+D (début) après " + t.ElapsedMilliseconds + " ms, champ : " + avant.Length + " caractères");
            if (appui.WaitOne(Reglages.DureeMaxMs)) limite = false;
            t = Stopwatch.StartNew();
            // On appuie souvent en finissant son dernier mot : on laisse le temps de l'entendre.
            if (!annule) { info("Envoi...", 0); Thread.Sleep(Reglages.FinPhraseMs); }
            if (!annule || Fenetre.ClaudeActif())
                if (Fenetre.Activer()) { Champ.Viser(); CtrlD(); }
            depuisArret = Stopwatch.StartNew();
            Journal.Noter("Ctrl+D (fin)");
        }
        finally
        {
            enDictee = false;
        }
        if (annule) { info("Dictée arrêtée", 2000); return; }

        bool recu = Attendre(avant);
        if (!recu) info("Aucun texte reçu de la dictée.", 4000);
        else if (limite) info("10 min atteintes : texte écrit mais pas envoyé.", 5000);
        else if (!Fenetre.ClaudeActif() || !Champ.Viser()) info("Claude n'est plus au premier plan : rien envoyé.", 5000);
        else if (!Envoyer()) info("Message peut-être pas parti : vérifie dans Claude.", 5000);
        else
        {
            Journal.Noter("envoyé " + t.ElapsedMilliseconds + " ms après le 2e appui");
            info("Envoyé", 1000);
        }
    }

    void RendreDiscord()
    {
        if (!muet) return;
        muet = false;
        Win.Touche(Reglages.MuetVk, Reglages.MuetScan, false, false);
        Journal.Noter("micro Discord rétabli");
    }

    // Raccourci "Dictation" de Claude Desktop : même effet que le bouton micro.
    static void CtrlD()
    {
        Win.Touche(0xA2, 0x1D, false, true); Win.Touche(0x44, 0x20, false, true);
        Win.Touche(0x44, 0x20, false, false); Win.Touche(0xA2, 0x1D, false, false);
    }

    // Attend la fin de la transcription. Claude complète encore le texte après l'arrêt :
    // on attend ce complément, puis que le champ ne bouge plus. S'il a mis du temps à
    // arriver, la suite aussi peut tarder : on attend alors plus longtemps.
    bool Attendre(string avant)
    {
        Stopwatch total = Stopwatch.StartNew(), stable = Stopwatch.StartNew();
        string dernier = Champ.Lire();
        Journal.Noter("champ : " + dernier.Length + " caractères");
        long attente = Reglages.StableMaxMs;                   // tant que rien n'a bougé
        bool complete = false;
        while (total.ElapsedMilliseconds < Reglages.AttenteMaxMs)
        {
            // Pas tout de suite : sinon on entend la fin de la phrase dans Discord.
            if (total.ElapsedMilliseconds >= Reglages.MuetApresMs) RendreDiscord();
            string t = Champ.Lire();
            if (t != dernier)
            {
                Journal.Noter("champ : " + t.Length + " caractères");
                dernier = t; stable = Stopwatch.StartNew();
                if (!complete)
                    attente = Math.Min(Reglages.StableMaxMs, Math.Max(Reglages.StableMs, total.ElapsedMilliseconds));
                complete = true;
            }
            else if (t != avant && t.Length > 0 && stable.ElapsedMilliseconds >= attente)
                return true;
            Thread.Sleep(40);
        }
        return false;
    }

    // Appuie sur Entrée et vérifie que le champ s'est vidé ; sinon, réessaie une fois.
    static bool Envoyer()
    {
        for (int essai = 1; essai <= 2; essai++)
        {
            if (!Fenetre.ClaudeActif()) return false;
            Win.Touche(0x0D, 0x1C, false, true);
            Win.Touche(0x0D, 0x1C, false, false);
            Stopwatch t = Stopwatch.StartNew();
            while (t.ElapsedMilliseconds < 1000)
            {
                Thread.Sleep(40);
                if (Champ.Lire().Length == 0) return true;
            }
            Journal.Noter("champ encore plein après Entrée (essai " + essai + ")");
        }
        return false;
    }
}

// ----------------------------------------------------------- FENÊTRE CLAUDE ----
static class Fenetre
{
    public static bool ClaudeActif() { return EstClaude(Win.GetForegroundWindow()); }

    static bool EstClaude(IntPtr h)
    {
        uint pid;
        Win.GetWindowThreadProcessId(h, out pid);
        return Micros.Nom(pid) == Reglages.Claude;
    }

    public static bool Activer()
    {
        if (ClaudeActif()) return true;
        IntPtr choix = IntPtr.Zero; long aire = -1;
        Win.EnumWindows(delegate(IntPtr h, IntPtr l)
        {
            if (!Win.IsWindowVisible(h) || Win.GetWindowTextLength(h) == 0 || !EstClaude(h)) return true;
            Win.RECT r; Win.GetWindowRect(h, out r);
            long a = (long)(r.R - r.L) * (r.B - r.T);
            if (a > aire) { aire = a; choix = h; }             // la plus grande = la principale
            return true;
        }, IntPtr.Zero);
        if (choix == IntPtr.Zero) return false;
        if (Win.IsIconic(choix)) Win.ShowWindow(choix, 9);
        for (int i = 0; i < 20; i++)
        {
            // Si Windows refuse le premier plan, on simule une touche qui n'existe pas
            // (0xE8, sans effet) : il l'accorde à l'auteur de la dernière frappe.
            if (i == 3) { Win.Touche(0xE8, 0, false, true); Win.Touche(0xE8, 0, false, false); }
            Win.SetForegroundWindow(choix);
            Thread.Sleep(30);
            if (ClaudeActif()) { Thread.Sleep(60); return true; }
        }
        return false;
    }
}

// ------------------------------------ CHAMP DE MESSAGE (API d'accessibilité) ----
static class Champ
{
    static bool EstChamp(AutomationElement e)
    {
        return e != null && e.Current.ControlType == ControlType.Edit;
    }

    static AutomationElement champ;                            // champ de message repéré par Viser()

    public static string Lire()
    {
        try
        {
            object v;
            if (champ != null && champ.TryGetCurrentPattern(ValuePattern.Pattern, out v))
                return (((ValuePattern)v).Current.Value ?? "").Trim();
        }
        catch (Exception) { }
        Viser();                                               // le champ a été recréé : on le retrouve
        return "";
    }

    // Si le curseur n'est pas déjà dans un champ, vise le dernier champ visible.
    public static bool Viser()
    {
        for (int essai = 0; essai < 5; essai++)
        {
            try
            {
                AutomationElement f = AutomationElement.FocusedElement;
                if (EstChamp(f)) { champ = f; return true; }
                AutomationElement racine = AutomationElement.FromHandle(Win.GetForegroundWindow());
                AutomationElementCollection liste = racine.FindAll(TreeScope.Descendants,
                    new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.Edit));
                for (int i = liste.Count - 1; i >= 0; i--)
                {
                    if (liste[i].Current.IsOffscreen) continue;
                    liste[i].SetFocus();
                    champ = liste[i];
                    Thread.Sleep(40);
                    return true;
                }
            }
            catch (Exception) { }
            Thread.Sleep(100);
        }
        return false;
    }
}

// ---------------------------------------------------- MICRO -------------------
static class Micros
{
    public static string Nom(uint pid)
    {
        try { using (Process p = Process.GetProcessById((int)pid)) return p.ProcessName.ToLowerInvariant(); }
        catch (Exception) { return ""; }
    }

    // Lecture seule : le micro par défaut est-il coupé ?
    public static bool EstCoupe()
    {
        try
        {
            IMMDevice micro;
            ((IMMDeviceEnumerator)new MMDeviceEnumerator()).GetDefaultAudioEndpoint(1, 0, out micro);
            Guid iid = typeof(IAudioEndpointVolume).GUID;
            object o; micro.Activate(ref iid, 23, IntPtr.Zero, out o);
            bool muet; ((IAudioEndpointVolume)o).GetMute(out muet);
            Journal.Noter("micro par défaut coupé : " + muet);
            return muet;
        }
        catch (Exception e) { Journal.Noter("micro illisible : " + e.Message); return false; }
    }
}

[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator { }

[ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDeviceEnumerator { void _1(); void GetDefaultAudioEndpoint(int flux, int role, out IMMDevice d); }

[ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDevice { void Activate(ref Guid iid, uint ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); }

[ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IAudioEndpointVolume
{
    void _1(); void _2(); void _3(); void _4(); void _5(); void _6(); void _7(); void _8(); void _9();
    void _10(); void _11(); void _12();
    void GetMute([MarshalAs(UnmanagedType.Bool)] out bool muet);
}

// ------------------------------------------------- PETITE BULLE PRÈS DU CURSEUR
class Bulle : Form
{
    readonly Label texte = new Label();
    readonly System.Windows.Forms.Timer fin = new System.Windows.Forms.Timer();

    public Bulle()
    {
        FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; TopMost = true;
        StartPosition = FormStartPosition.Manual; BackColor = Color.FromArgb(38, 38, 36);
        AutoSize = true; AutoSizeMode = AutoSizeMode.GrowAndShrink; Padding = new Padding(10, 7, 10, 7);
        texte.AutoSize = true; texte.ForeColor = Color.White; texte.Font = new Font("Segoe UI", 10f);
        texte.Location = new Point(10, 7);
        Controls.Add(texte);
        fin.Tick += delegate { fin.Stop(); Hide(); };
    }
    protected override bool ShowWithoutActivation { get { return true; } }
    protected override CreateParams CreateParams
    {   // ne prend jamais le focus et laisse passer les clics
        get { CreateParams c = base.CreateParams; c.ExStyle |= 0x08000000 | 0x80 | 0x20 | 0x8; return c; }
    }
    public void Montrer(string t, int duree)
    {
        fin.Stop(); texte.Text = t;
        Location = new Point(Cursor.Position.X + 16, Cursor.Position.Y + 20);
        if (!Visible) Show();
        if (duree > 0) { fin.Interval = duree; fin.Start(); }
    }
}

// ------------------------------------------------------------ APPELS WINDOWS ---
static class Win
{
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Explicit, Size = 40)] struct INPUT     // disposition 64 bits
    {
        [FieldOffset(0)] public uint type;
        [FieldOffset(8)] public ushort vk;
        [FieldOffset(10)] public ushort scan;
        [FieldOffset(12)] public uint flags;
    }
    [StructLayout(LayoutKind.Sequential)] public struct RAWINPUTDEVICE { public ushort page, usage; public uint flags; public IntPtr cible; }
    [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint vk);
    [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr h, int id);
    [DllImport("user32.dll")] public static extern bool RegisterRawInputDevices(RAWINPUTDEVICE[] d, uint n, int taille);
    [DllImport("user32.dll")] public static extern int GetRawInputData(IntPtr h, uint cmd, byte[] t, ref uint n, int entete);
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vk);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc p, IntPtr l);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowTextLength(IntPtr h);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll", SetLastError = true)] static extern uint SendInput(uint n, INPUT[] i, int taille);

    public static void Touche(ushort vk, ushort scan, bool etendue, bool bas)
    {
        INPUT[] i = new INPUT[1];
        i[0].type = 1; i[0].vk = vk; i[0].scan = scan;
        i[0].flags = (etendue ? 1u : 0u) | (bas ? 0u : 2u);
        SendInput(1, i, 40);
    }
}
