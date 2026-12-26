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
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Automation;
using System.Windows.Forms;
using Microsoft.Win32;

static class Reglages
{
    public const string Version = "1.1.0";
    public const string Notice = "https://github.com/BaamAgnis/dictee-claude";
    public const string Claude = "claude";      // nom du programme Claude Desktop
    public const int StableMs = 400;            // le texte ne bouge plus depuis... => envoi
    public const int StableMaxMs = 1200;        // ...ou jusqu'à ce temps si la transcription est lente
    public const int AttenteMaxMs = 8000;       // au-delà, on n'envoie rien
    public const int DureeMaxMs = 600000;       // arrêt de sécurité au bout de 10 min
    const string Cle = @"Software\DicteeClaude";
    const string CleRun = @"Software\Microsoft\Windows\CurrentVersion\Run";

    // --- Modifiables dans la fenêtre "Réglages", gardés dans le registre de l'utilisateur ---
    public static volatile int Choix;                // 0 = rien, 1..3 = bouton de souris, >= 1000 = touche
    public static volatile bool CouperDiscord = true;
    public static volatile int ToucheDiscord = 9;    // 6..10 pour F6..F10
    public static volatile bool PauseJeux = true;
    public static volatile string AutresJeux = "";
    public static volatile int FinPhraseMs = 350;    // on écoute encore ce temps après le 2e appui (dernier mot)
    public static volatile int MuetApresMs = 250;    // puis on reste muet dans Discord encore ce temps

    public static ushort MuetVk { get { return (ushort)(0x6F + ToucheDiscord); } }      // F1 = 0x70
    public static ushort MuetScan { get { return (ushort)(0x3A + ToucheDiscord); } }    // F1 = 0x3B

    // PRUDENCE ANTI-TRICHE : tant qu'un de ces programmes tourne, l'outil est en pause
    // complète (bouton non écouté, aucune touche simulée), sauf si l'option est décochée.
    public static readonly string[] Jeux =
        { "cs2", "VALORANT", "VALORANT-Win64-Shipping", "League of Legends", "deadlock",
          "RobloxPlayerBeta", "Overwatch", "FACEIT", "faceitclient",
          "EasyAntiCheat", "EasyAntiCheat_EOS", "BEService", "BEService_x64" };

    public static void Charger()
    {
        using (RegistryKey k = Registry.CurrentUser.CreateSubKey(Cle))
        {
            Choix = Lire(k, "Choix", 0, 0, 1255);
            CouperDiscord = Lire(k, "CouperDiscord", 1, 0, 1) == 1;
            ToucheDiscord = Lire(k, "ToucheDiscord", 9, 6, 10);
            PauseJeux = Lire(k, "PauseJeux", 1, 0, 1) == 1;
            AutresJeux = Convert.ToString(k.GetValue("AutresJeux", ""));
            FinPhraseMs = Lire(k, "FinPhraseMs", 350, 0, 2000);
            MuetApresMs = Lire(k, "MuetApresMs", 250, 0, 2000);
        }
        if (AuDemarrage) AuDemarrage = true;         // met à jour le chemin si l'outil a changé
    }

    static int Lire(RegistryKey k, string nom, int defaut, int min, int max)
    {
        int v;
        if (!int.TryParse(Convert.ToString(k.GetValue(nom, defaut)), out v)) return defaut;
        return v < min || v > max ? defaut : v;
    }

    public static void Enregistrer()
    {
        using (RegistryKey k = Registry.CurrentUser.CreateSubKey(Cle))
        {
            k.SetValue("Choix", Choix);
            k.SetValue("CouperDiscord", CouperDiscord ? 1 : 0);
            k.SetValue("ToucheDiscord", ToucheDiscord);
            k.SetValue("PauseJeux", PauseJeux ? 1 : 0);
            k.SetValue("AutresJeux", AutresJeux);
            k.SetValue("FinPhraseMs", FinPhraseMs);
            k.SetValue("MuetApresMs", MuetApresMs);
        }
    }

    public static bool AuDemarrage
    {
        get { using (RegistryKey k = Registry.CurrentUser.CreateSubKey(CleRun)) return k.GetValue("DicteeClaude") != null; }
        set
        {
            using (RegistryKey k = Registry.CurrentUser.CreateSubKey(CleRun))
                if (value) k.SetValue("DicteeClaude", "\"" + Application.ExecutablePath + "\" --demarrage");
                else k.DeleteValue("DicteeClaude", false);
        }
    }

    // Nom du premier jeu protégé qui tourne, ou "".
    public static string JeuEnCours()
    {
        List<string> noms = new List<string>(Jeux);
        foreach (string n in AutresJeux.Split(','))
        {
            string p = n.Trim();
            if (p.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) p = p.Substring(0, p.Length - 4);
            if (p.Length > 0) noms.Add(p);
        }
        foreach (string n in noms) if (Tourne(n)) return n;
        return "";
    }

    public static bool Tourne(string nom)
    {
        Process[] ps = Process.GetProcessesByName(nom);
        foreach (Process p in ps) p.Dispose();
        return ps.Length > 0;
    }
}

// ------------------------------------------------------------ ICÔNE + BOUTON --
class Appli : ApplicationContext
{
    readonly NotifyIcon icone = new NotifyIcon();
    readonly Bulle bulle = new Bulle();
    readonly System.Windows.Forms.Timer veille = new System.Windows.Forms.Timer();
    readonly Ecoute ecoute;
    readonly FenetrePrincipale fenetre;
    bool enChoix;

    public readonly Dictee Dictee;
    public string Pause = "";                   // programme qui met l'outil en pause, ou ""
    public bool ToucheRefusee;                  // la touche choisie est prise par un autre programme

    [STAThread]
    static void Main(string[] args)
    {
        bool premier;
        using (Mutex m = new Mutex(true, "DicteeClaude_instance", out premier))
        {
            if (!premier) return;
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new Appli(args.Length > 0 && args[0] == "--demarrage"));
        }
    }

    Appli(bool discret)
    {
        IntPtr h = bulle.Handle;                // crée la fenêtre sur ce fil
        Reglages.Charger();
        Dictee = new Dictee(Info);
        ecoute = new Ecoute(Appui);
        fenetre = new FenetrePrincipale(this);
        h = fenetre.Handle;

        MenuItem ouvrir = new MenuItem("Ouvrir Dictée Claude");
        ouvrir.DefaultItem = true;
        ouvrir.Click += delegate { Ouvrir(0); };
        MenuItem tester = new MenuItem("Tester");
        tester.Click += delegate { Ouvrir(1); };
        MenuItem regler = new MenuItem("Réglages");
        regler.Click += delegate { Ouvrir(2); };
        MenuItem quitter = new MenuItem("Quitter");
        quitter.Click += delegate { ExitThread(); };
        icone.Icon = Dessin.Icone();
        icone.ContextMenu = new ContextMenu(new MenuItem[] { ouvrir, tester, regler, new MenuItem("-"), quitter });
        icone.MouseClick += delegate(object o, MouseEventArgs e) { if (e.Button == MouseButtons.Left) Ouvrir(-1); };
        icone.Visible = true;

        Pause = Reglages.PauseJeux ? Reglages.JeuEnCours() : "";
        Appliquer();
        veille.Interval = 3000;
        veille.Tick += delegate { Surveiller(); };
        veille.Start();
        Journal.Noter("lancement " + Reglages.Version + ", " + Noms.De(Reglages.Choix) + (Pause != "" ? ", pause : " + Pause : ""));
        if (!discret || Reglages.Choix == 0) Ouvrir(0);
        else Info("Dictée Claude est prête (" + Noms.De(Reglages.Choix) + ")", 3000);
    }

    public void Ouvrir(int page) { fenetre.Montrer(page); }

    void Appui(int c)
    {
        if (enChoix || c != Reglages.Choix) return;
        // Sur la page de test, l'appui est seulement constaté (sauf pour arrêter une dictée).
        if (fenetre.EnTest && !Dictee.EnCours) { Journal.Noter("appui de test"); fenetre.AppuiRecu(); return; }
        Dictee.Basculer(c);
    }

    public void ChoisirBouton()
    {
        if (enChoix) return;
        enChoix = true;
        Dictee.Annuler();
        ecoute.Arreter();
        try
        {
            using (FenetreChoix f = new FenetreChoix())
                if (f.ShowDialog(fenetre) == DialogResult.OK) { Reglages.Choix = f.Choix; Reglages.Enregistrer(); }
        }
        finally { enChoix = false; }
        Appliquer();
    }

    // N'écoute que le bouton ou la touche choisis.
    void Appliquer()
    {
        ecoute.Arreter();
        ToucheRefusee = Pause == "" && !enChoix && !ecoute.Demarrer(Reglages.Choix);
        if (ToucheRefusee) Info(Noms.De(Reglages.Choix) + " est déjà prise par un autre programme.", 5000);
        icone.Text = Pause == "" ? "Dictée Claude" : "Dictée Claude (en pause : " + (Pause.Length > 25 ? Pause.Substring(0, 25) : Pause) + ")";
    }

    public void Surveiller()
    {
        string jeu = Reglages.PauseJeux ? Reglages.JeuEnCours() : "";
        if (jeu == Pause) return;
        Pause = jeu;
        Journal.Noter(jeu != "" ? "pause : " + jeu : "fin de pause");
        Appliquer();
        if (jeu != "") Dictee.Annuler();
    }

    public void Info(string texte, int duree)
    {
        Journal.Noter("bulle : " + texte);
        try { bulle.BeginInvoke((MethodInvoker)delegate { bulle.Montrer(texte, duree); }); }
        catch (InvalidOperationException) { }
    }

    protected override void ExitThreadCore()
    {
        ecoute.Arreter();
        Dictee.Annuler();
        fenetre.ArreterTests();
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
    public static readonly string Fichier = System.IO.Path.Combine(
        System.IO.Path.GetDirectoryName(Application.ExecutablePath), "journal.txt");

    public static void Noter(string ligne)
    {
        lock (verrou)
            try
            {
                System.IO.FileInfo f = new System.IO.FileInfo(Fichier);
                if (f.Exists && f.Length > 200000) f.Delete();
                System.IO.File.AppendAllText(Fichier,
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
    public volatile string Derniere = "";       // résultat de la dernière dictée, pour la fenêtre
    Stopwatch depuisArret;                      // lancé au 2e appui
    volatile bool muet;                         // la touche de Discord est enfoncée

    public Dictee(Action<string, int> info)
    {
        this.info = delegate(string t, int d)
        {
            if (d > 0) Derniere = DateTime.Now.ToString("HH:mm") + "  " + t;   // les étapes intermédiaires ont d = 0
            info(t, d);
        };
    }

    public void Basculer(int bouton)
    {
        Journal.Noter("appui : " + Noms.De(bouton));
        if (Interlocked.CompareExchange(ref occupe, 1, 0) == 0)
        {
            appui.Reset(); annule = false; depuisArret = null;
            Thread t = new Thread((ThreadStart)delegate { Cycle(Dicter); });
            t.IsBackground = true;
            t.SetApartmentState(ApartmentState.MTA);
            t.Start();
        }
        else if (enDictee) appui.Set();         // 2e appui ; ignoré pendant l'envoi
    }

    public bool EnCours { get { return enDictee; } }

    public void Annuler()
    {
        if (enDictee)
        {
            annule = true; appui.Set();
            for (int i = 0; i < 40 && enDictee; i++) Thread.Sleep(50);
        }
        RendreDiscord();
    }

    void Cycle(Action travail)
    {
        try { travail(); }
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
            if (Reglages.CouperDiscord) { muet = true; Win.Touche(Reglages.MuetVk, Reglages.MuetScan, false, true); }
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

    // Essai guidé, lancé depuis la fenêtre : dicte 5 secondes et n'envoie rien.
    // etape(numéro, réussi, détail) est appelée au fur et à mesure.
    public bool Essayer(Action<int, bool, string> etape, Action fini)
    {
        if (Interlocked.CompareExchange(ref occupe, 1, 0) != 0) return false;
        appui.Reset(); annule = false; depuisArret = null;
        Thread t = new Thread((ThreadStart)delegate
        {
            Cycle(delegate { Essai(etape); });
            fini();
        });
        t.IsBackground = true;
        t.SetApartmentState(ApartmentState.MTA);
        t.Start();
        return true;
    }

    void Essai(Action<int, bool, string> etape)
    {
        Journal.Noter("essai guidé");
        if (!Fenetre.Activer()) { etape(0, false, "Claude Desktop n'est pas ouvert, ou sa fenêtre est fermée."); return; }
        if (!Champ.Viser()) { etape(0, false, "Fenêtre trouvée, mais pas le champ de message. Ouvre une conversation."); return; }
        etape(0, true, "Fenêtre et champ de message trouvés.");
        string avant = Champ.Lire();
        enDictee = true;
        bool demarree;
        try
        {
            CtrlD();
            info("● Parle maintenant (5 secondes)", 0);
            Thread.Sleep(900);
            demarree = Champ.DicteeActive();
            etape(1, demarree, demarree ? "La dictée de Claude a démarré."
                : "Démarrage non détecté. Vérifie Ctrl+D dans Claude, et que son micro n'est pas resté allumé.");
            appui.WaitOne(4100);
            if (!annule && Fenetre.Activer())
            {
                Champ.Viser();
                // Ne rappuie que si une dictée tourne : sinon Ctrl+D en lancerait une.
                if (demarree || Champ.DicteeActive() || Champ.Lire() != avant) CtrlD();
                Thread.Sleep(300);
                if (Champ.DicteeActive()) CtrlD();
            }
        }
        finally { enDictee = false; }
        if (annule) { info("Essai arrêté", 2000); return; }
        info("Transcription...", 0);
        bool recu = Attendre(avant);
        int n = Math.Max(0, Champ.Lire().Length - avant.Length);
        etape(2, recu, recu ? "Texte reçu (" + n + " caractères). Il est resté dans Claude, rien n'a été envoyé."
            : "Aucun texte reçu. Teste ton micro ci-dessus, puis le bouton micro de Claude.");
        info(recu ? "Essai réussi" : "Essai : aucun texte reçu", 2500);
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

    // Fenêtre principale de Claude Desktop, ou zéro.
    public static IntPtr Trouver()
    {
        IntPtr choix = IntPtr.Zero; long aire = -1;
        Win.EnumWindows(delegate(IntPtr h, IntPtr l)
        {
            if (!Win.IsWindowVisible(h) || Win.GetWindowTextLength(h) == 0 || !EstClaude(h)) return true;
            Win.RECT r; Win.GetWindowRect(h, out r);
            long a = (long)(r.R - r.L) * (r.B - r.T);
            if (a > aire) { aire = a; choix = h; }             // la plus grande = la principale
            return true;
        }, IntPtr.Zero);
        return choix;
    }

    public static bool Activer()
    {
        if (ClaudeActif()) return true;
        IntPtr choix = Trouver();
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

    // La dictée tourne-t-elle ? On cherche le bouton d'arrêt de Claude (français ou anglais).
    // Aucun nom de bouton n'est noté dans le journal.
    public static bool DicteeActive()
    {
        try
        {
            AutomationElement racine = AutomationElement.FromHandle(Win.GetForegroundWindow());
            foreach (AutomationElement e in racine.FindAll(TreeScope.Descendants, new OrCondition(
                new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.Button),
                new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.CheckBox))))
            {
                string n = (e.Current.Name ?? "").ToLowerInvariant();
                if (n.StartsWith("arrêter la dictée") || n.StartsWith("stop dictation") || n.StartsWith("stop recording")) return true;
            }
        }
        catch (Exception) { }
        return false;
    }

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
    public static bool EstCoupe() { bool m = Coupe(); Journal.Noter("micro par défaut coupé : " + m); return m; }

    public static bool Coupe()
    {
        try
        {
            IMMDevice micro;
            ((IMMDeviceEnumerator)new MMDeviceEnumerator()).GetDefaultAudioEndpoint(1, 0, out micro);
            Guid iid = typeof(IAudioEndpointVolume).GUID;
            object o; micro.Activate(ref iid, 23, IntPtr.Zero, out o);
            bool muet; ((IAudioEndpointVolume)o).GetMute(out muet);
            return muet;
        }
        catch (Exception) { return false; }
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

// ------------------------------------------------------- FENÊTRE PRINCIPALE ----
static class Dessin
{
    public static readonly Color Fond = Color.FromArgb(250, 250, 248), Encre = Color.FromArgb(32, 38, 36),
        Doux = Color.FromArgb(98, 106, 103), Trait = Color.FromArgb(224, 227, 224), Barre = Color.FromArgb(24, 52, 46),
        Vert = Color.FromArgb(22, 125, 84), Rouge = Color.FromArgb(190, 52, 42), Ambre = Color.FromArgb(168, 104, 0);

    // Micro blanc sur fond vert, dessiné ici pour garder un seul fichier.
    public static Icon Icone()
    {
        using (Bitmap b = new Bitmap(32, 32))
        {
            using (Graphics g = Graphics.FromImage(b))
            using (Brush fond = new SolidBrush(Vert))
            using (Pen p = new Pen(Color.White, 2.4f))
            {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.FillEllipse(fond, 0, 0, 31, 31);
                g.FillEllipse(Brushes.White, 12, 6, 8, 8);
                g.FillRectangle(Brushes.White, 12, 10, 8, 6);
                g.FillEllipse(Brushes.White, 12, 11, 8, 8);
                g.DrawArc(p, 9, 9, 14, 13, 0, 180);
                g.DrawLine(p, 16, 22, 16, 26);
                g.DrawLine(p, 12, 26, 20, 26);
            }
            return Icon.FromHandle(b.GetHicon());
        }
    }
}

// Une ligne "état + titre + explication + bouton".
class Ligne
{
    readonly Label signe = new Label(), titre = new Label(), detail = new Label();
    public readonly Button Bouton = new Button();

    public Ligne(Control page, int y, string nom, string action, EventHandler clic)
    {
        signe.SetBounds(28, y, 28, 26); signe.Font = new Font("Segoe UI Symbol", 13f, FontStyle.Bold);
        titre.SetBounds(60, y + 1, 380, 22); titre.Font = new Font("Segoe UI", 10.5f, FontStyle.Bold);
        titre.Text = nom; titre.ForeColor = Dessin.Encre;
        detail.SetBounds(60, y + 24, 385, 38); detail.ForeColor = Dessin.Doux;
        page.Controls.Add(signe); page.Controls.Add(titre); page.Controls.Add(detail);
        if (action != null)
        {
            Bouton.Text = action; Bouton.SetBounds(456, y + 4, 146, 32); Bouton.Click += clic;
            FenetrePrincipale.Habiller(Bouton); page.Controls.Add(Bouton);
        }
        Dire(null, "");
    }

    // true = bon, false = problème, null = neutre
    public void Dire(bool? bon, string texte)
    {
        string s = bon == null ? "–" : bon.Value ? "✓" : "✕";
        Color c = bon == null ? Dessin.Doux : bon.Value ? Dessin.Vert : Dessin.Rouge;
        if (signe.Text != s) signe.Text = s;
        if (signe.ForeColor != c) signe.ForeColor = c;
        if (detail.Text != texte) detail.Text = texte;
    }
}

class FenetrePrincipale : Form
{
    readonly Appli appli;
    readonly Panel[] pages = new Panel[4];
    readonly Button[] onglets = new Button[4];
    readonly System.Windows.Forms.Timer rythme = new System.Windows.Forms.Timer();
    readonly NiveauMicro micro = new NiveauMicro();
    int page, tours;
    bool prevenu;

    Label bandeau, derniere;
    Ligne lClaude, lMicro, lBouton, lDiscord, lJeux;             // guide
    Ligne tBouton, tMicro, tDiscord, tClaude, tDictee, tTexte;   // tests
    Panel jauge, jaugePleine;
    int finMicro, picMicro;
    Label choixActuel;

    public FenetrePrincipale(Appli appli)
    {
        this.appli = appli;
        Text = "Dictée Claude"; Icon = Dessin.Icone(); Font = new Font("Segoe UI", 9.5f);
        ClientSize = new Size(800, 600); FormBorderStyle = FormBorderStyle.FixedSingle; MaximizeBox = false;
        StartPosition = FormStartPosition.CenterScreen; BackColor = Dessin.Fond;

        Panel barre = new Panel(); barre.SetBounds(0, 0, 168, 600); barre.BackColor = Dessin.Barre;
        Texte(barre, 18, 20, 140, 50, "Dictée\r\nClaude", 13f, true, Color.White);
        string[] noms = { "Démarrer", "Tester", "Réglages", "Aide" };
        for (int i = 0; i < 4; i++)
        {
            int n = i;
            Button b = onglets[i] = new Button();
            b.Text = noms[i]; b.SetBounds(0, 92 + i * 44, 168, 44); b.FlatStyle = FlatStyle.Flat;
            b.FlatAppearance.BorderSize = 0; b.TextAlign = ContentAlignment.MiddleLeft; b.Padding = new Padding(14, 0, 0, 0);
            b.ForeColor = Color.White; b.Font = new Font("Segoe UI", 10.5f);
            b.Click += delegate { Aller(n); };
            barre.Controls.Add(b);
            Panel p = pages[i] = new Panel();
            p.SetBounds(168, 0, 632, 600); p.BackColor = Dessin.Fond; p.Visible = false;
            Controls.Add(p);
        }
        Texte(barre, 18, 566, 140, 20, "version " + Reglages.Version, 8.5f, false, Color.FromArgb(170, 195, 187));
        Controls.Add(barre);

        PageDemarrer(pages[0]); PageTester(pages[1]); PageReglages(pages[2]); PageAide(pages[3]);
        Aller(0);
        rythme.Interval = 50;
        rythme.Tick += delegate { Battre(); };
    }

    // ---- petites aides de mise en page ----
    static Label Texte(Control p, int x, int y, int l, int h, string t, float taille, bool gras, Color c)
    {
        Label a = new Label();
        a.SetBounds(x, y, l, h); a.Text = t; a.ForeColor = c; a.UseMnemonic = false;
        a.Font = new Font("Segoe UI", taille, gras ? FontStyle.Bold : FontStyle.Regular);
        p.Controls.Add(a);
        return a;
    }
    public static void Habiller(Button b)
    {
        b.FlatStyle = FlatStyle.Flat; b.FlatAppearance.BorderColor = Color.FromArgb(188, 196, 192);
        b.BackColor = Color.White; b.ForeColor = Dessin.Encre;
    }
    static Button Bouton(Control p, int x, int y, int l, string t, EventHandler clic)
    {
        Button b = new Button(); b.Text = t; b.SetBounds(x, y, l, 32); b.Click += clic; Habiller(b); p.Controls.Add(b);
        return b;
    }
    static void Separer(Control p, int y)
    {
        Panel t = new Panel(); t.SetBounds(28, y, 574, 1); t.BackColor = Dessin.Trait; p.Controls.Add(t);
    }
    static void Titre(Control p, string t, string sous)
    {
        Texte(p, 26, 20, 580, 34, t, 16f, true, Dessin.Encre);
        Texte(p, 28, 56, 574, 40, sous, 9.5f, false, Dessin.Doux);
    }
    static void Lancer(string cible)
    {
        try { Process.Start(cible); } catch (Exception e) { MessageBox.Show(e.Message, "Dictée Claude"); }
    }

    // ---- navigation ----
    public bool EnTest { get { return Visible && page == 1 && ActiveForm == this; } }

    void Aller(int n)
    {
        page = n;
        for (int i = 0; i < 4; i++)
        {
            pages[i].Visible = i == n;
            onglets[i].BackColor = i == n ? Dessin.Vert : Dessin.Barre;
        }
        if (n != 1) micro.Arreter();
        tours = 0;
    }

    public void Montrer(int n)
    {
        if (n >= 0) Aller(n);
        Show();
        if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
        Activate();
        rythme.Start(); Rafraichir();
    }

    protected override void OnFormClosing(FormClosingEventArgs e)
    {
        if (e.CloseReason == CloseReason.UserClosing)
        {
            e.Cancel = true; ArreterTests(); Hide(); rythme.Stop();
            if (!prevenu) { prevenu = true; appli.Info("Dictée Claude reste active, près de l'horloge", 4000); }
        }
        base.OnFormClosing(e);
    }

    void Battre()
    {
        if (page == 1) JaugeMicro();
        if (tours++ % 20 == 0) Rafraichir();                     // une fois par seconde
    }

    // ---- 1. Démarrer ----
    void PageDemarrer(Panel p)
    {
        Titre(p, "Mise en route", "Un appui sur ton bouton : Claude passe devant et t'écoute. Un deuxième : ton message part. Voici ce qu'il faut pour que ça marche.");
        lClaude = new Ligne(p, 108, "1. Claude Desktop est ouvert", "Télécharger", delegate { Lancer("https://claude.com/download"); });
        lMicro = new Ligne(p, 176, "2. Ton micro n'est pas coupé", "Tester le micro", delegate { Aller(1); });
        lBouton = new Ligne(p, 244, "3. Ton bouton est choisi", "Choisir...", delegate { appli.ChoisirBouton(); Rafraichir(); });
        lDiscord = new Ligne(p, 312, "4. Discord (facultatif)", "Comment faire", delegate { Aller(3); });
        lJeux = new Ligne(p, 380, "5. Aucun jeu ne met l'outil en pause", "Options", delegate { Aller(2); });
        Separer(p, 452);
        bandeau = Texte(p, 28, 464, 420, 44, "", 11f, true, Dessin.Encre);
        derniere = Texte(p, 28, 512, 574, 40, "", 9f, false, Dessin.Doux);
        Bouton(p, 456, 466, 146, "Faire un essai", delegate { Aller(1); });
        Texte(p, 28, 562, 574, 22, "Tu peux fermer cette fenêtre : l'outil reste actif. Clique sur son icône près de l'horloge pour la rouvrir.", 8.5f, false, Dessin.Doux);
    }

    void Rafraichir()
    {
        if (page != 0) return;
        bool claude = Fenetre.Trouver() != IntPtr.Zero, coupe = Micros.Coupe(), choisi = Reglages.Choix != 0 && !appli.ToucheRefusee;
        lClaude.Dire(claude, claude ? "Fenêtre trouvée." : "Fenêtre introuvable. Ouvre Claude Desktop et garde une conversation affichée. Le site web dans un navigateur ne suffit pas.");
        lMicro.Dire(coupe ? false : (bool?)true, coupe ? "Il est coupé dans Windows ou sur ton casque. Réactive-le." : "Teste-le aussi pour vérifier qu'on t'entend.");
        lBouton.Dire(choisi, appli.ToucheRefusee ? "La " + Noms.De(Reglages.Choix) + " est déjà prise par un autre programme. Choisis-en une autre."
            : Reglages.Choix == 0 ? "Choisis un bouton de ta souris ou une touche." : "Actuel : " + Noms.De(Reglages.Choix) + ".");
        bool discord = Reglages.Tourne("Discord");
        lDiscord.Dire(null, !Reglages.CouperDiscord ? "Coupure désactivée dans les réglages : on t'entend dans Discord pendant que tu dictes."
            : discord ? "Associe F" + Reglages.ToucheDiscord + " à « Push to Mute » dans Discord pour qu'on ne t'entende pas dicter."
            : "Discord n'est pas lancé. Rien à faire si tu ne l'utilises pas.");
        lJeux.Dire(appli.Pause == "", appli.Pause != "" ? "En pause à cause de « " + appli.Pause + " ». Quitte ce programme (il peut tourner en arrière-plan)."
            : Reglages.PauseJeux ? "Aucun jeu protégé n'est ouvert." : "Pause désactivée dans les réglages : l'outil reste actif pendant les jeux.");
        bool pret = claude && !coupe && choisi && appli.Pause == "";
        bandeau.Text = pret ? "Tout est prêt : appuie sur ton bouton et parle." : "Il reste un point à régler, marqué en rouge.";
        bandeau.ForeColor = pret ? Dessin.Vert : Dessin.Rouge;
        derniere.Text = appli.Dictee.Derniere == "" ? "" : "Dernière dictée : " + appli.Dictee.Derniere;
    }

    // ---- 2. Tester ----
    void PageTester(Panel p)
    {
        Titre(p, "Tester", "Vérifie chaque élément séparément. Sur cette page, ton bouton ne lance pas de vraie dictée.");
        tBouton = new Ligne(p, 100, "Ton bouton", "Changer...", delegate { appli.ChoisirBouton(); tBouton.Dire(null, "Appuie sur ton bouton maintenant."); });
        tBouton.Dire(null, "Appuie sur ton bouton maintenant. Rien ne se passe ? Regarde la page Aide.");
        Separer(p, 168);
        tMicro = new Ligne(p, 180, "Ton micro", "Écouter 6 s", delegate { TesterMicro(); });
        tMicro.Dire(null, "Clique et parle normalement. Le son est mesuré, jamais enregistré.");
        jauge = new Panel(); jauge.SetBounds(60, 244, 380, 10); jauge.BackColor = Dessin.Trait; p.Controls.Add(jauge);
        jaugePleine = new Panel(); jaugePleine.SetBounds(0, 0, 0, 10); jaugePleine.BackColor = Dessin.Vert; jauge.Controls.Add(jaugePleine);
        Separer(p, 268);
        tDiscord = new Ligne(p, 280, "La coupure dans Discord", "Couper 6 s", delegate { TesterDiscord(); });
        tDiscord.Dire(null, "Rejoins un salon vocal, clique, puis parle : le contour vert de ton avatar ne doit pas s'allumer.");
        Separer(p, 348);
        tClaude = new Ligne(p, 360, "La dictée complète, sans envoi", "Lancer l'essai", delegate { TesterDictee(); });
        tDictee = new Ligne(p, 424, "Dictée démarrée", null, null);
        tTexte = new Ligne(p, 488, "Texte reçu", null, null);
        RemettreEssai();
        Texte(p, 28, 562, 574, 22, "Pendant l'essai, Claude passe devant et t'écoute 5 secondes. Dis une phrase courte.", 8.5f, false, Dessin.Doux);
    }

    void RemettreEssai()
    {
        tClaude.Dire(null, "Vérifie d'abord que Claude et son champ de message sont trouvés.");
        tDictee.Dire(null, "En attente."); tTexte.Dire(null, "En attente.");
    }

    public void AppuiRecu()
    {
        tBouton.Dire(true, "Appui reçu à " + DateTime.Now.ToString("HH:mm:ss") + " (" + Noms.De(Reglages.Choix) + ").");
    }

    void TesterMicro()
    {
        if (micro.Actif) return;
        if (Micros.Coupe()) { tMicro.Dire(false, "Il est coupé dans Windows ou sur ton casque. Réactive-le, puis recommence."); return; }
        if (!micro.Demarrer()) { tMicro.Dire(false, "Windows refuse l'accès au micro. Vérifie Paramètres > Confidentialité > Microphone."); return; }
        picMicro = 0; finMicro = Environment.TickCount + 6000;
        tMicro.Dire(null, "Parle maintenant...");
    }

    void JaugeMicro()
    {
        if (!micro.Actif) { if (jaugePleine.Width > 0) jaugePleine.Width = 0; return; }
        int n = micro.Lire();                                    // 0 à 100
        picMicro = Math.Max(picMicro, n);
        jaugePleine.Width = Math.Max(n, 0) * jauge.Width / 100;
        if (Environment.TickCount - finMicro < 0) return;
        micro.Arreter(); jaugePleine.Width = 0;
        Journal.Noter("test micro : pic " + picMicro + " %");
        if (picMicro >= 8) tMicro.Dire(true, "On t'entend (niveau maximum : " + picMicro + " %).");
        else if (picMicro >= 2) tMicro.Dire(false, "Son très faible (" + picMicro + " %). Rapproche-toi ou monte le volume du micro dans Windows.");
        else tMicro.Dire(false, "Aucun son. Ce n'est peut-être pas le bon micro : vérifie Paramètres > Système > Son > Entrée.");
    }

    void TesterDiscord()
    {
        if (appli.Pause != "") { tDiscord.Dire(false, "Outil en pause à cause de « " + appli.Pause + " »."); return; }
        if (!Reglages.Tourne("Discord")) { tDiscord.Dire(false, "Discord n'est pas lancé."); return; }
        tDiscord.Bouton.Enabled = false;
        ushort vk = Reglages.MuetVk, scan = Reglages.MuetScan;
        tDiscord.Dire(null, "F" + Reglages.ToucheDiscord + " est maintenue : parle. Le contour vert ne doit pas s'allumer.");
        Win.Touche(vk, scan, false, true); testDiscord = true; vkTest = vk; scanTest = scan;
        System.Windows.Forms.Timer t = new System.Windows.Forms.Timer(); t.Interval = 6000;
        t.Tick += delegate
        {
            t.Dispose(); FinDiscord();
            tDiscord.Dire(null, "Terminé. Le contour s'est allumé ? Le raccourci manque dans Discord : regarde la page Aide.");
        };
        t.Start();
    }

    bool testDiscord; ushort vkTest, scanTest;
    void FinDiscord()
    {
        if (!testDiscord) return;
        testDiscord = false; Win.Touche(vkTest, scanTest, false, false); tDiscord.Bouton.Enabled = true;
    }

    public void ArreterTests() { micro.Arreter(); FinDiscord(); }

    void TesterDictee()
    {
        if (appli.Pause != "") { tClaude.Dire(false, "Outil en pause à cause de « " + appli.Pause + " »."); return; }
        ArreterTests(); RemettreEssai();
        Ligne[] l = { tClaude, tDictee, tTexte };
        tClaude.Bouton.Enabled = false;
        bool ok = appli.Dictee.Essayer(
            delegate(int i, bool bon, string t) { Journal.Noter("essai " + (i + 1) + (bon ? " : bon" : " : échec")); BeginInvoke((MethodInvoker)delegate { l[i].Dire(bon, t); }); },
            delegate { BeginInvoke((MethodInvoker)delegate { tClaude.Bouton.Enabled = true; Win.SetForegroundWindow(Handle); Activate(); }); });
        if (!ok) { tClaude.Bouton.Enabled = true; tClaude.Dire(false, "Une dictée est déjà en cours."); }
    }

    // ---- 3. Réglages ----
    void PageReglages(Panel p)
    {
        Titre(p, "Réglages", "Chaque changement est enregistré tout de suite.");
        Texte(p, 28, 92, 200, 22, "Bouton de dictée", 10.5f, true, Dessin.Encre);
        choixActuel = Texte(p, 28, 116, 400, 22, "", 9.5f, false, Dessin.Doux);
        p.VisibleChanged += delegate { choixActuel.Text = "Actuel : " + Noms.De(Reglages.Choix); };
        Bouton(p, 456, 98, 146, "Changer...", delegate { appli.ChoisirBouton(); choixActuel.Text = "Actuel : " + Noms.De(Reglages.Choix); });
        Separer(p, 148);

        CheckBox discord = Case(p, 160, "Couper mon micro dans Discord pendant la dictée", Reglages.CouperDiscord);
        Texte(p, 48, 186, 300, 22, "Touche associée à « Push to Mute » :", 9.5f, false, Dessin.Doux);
        ComboBox touche = new ComboBox(); touche.DropDownStyle = ComboBoxStyle.DropDownList; touche.SetBounds(456, 182, 146, 26);
        for (int i = 6; i <= 10; i++) touche.Items.Add("F" + i);
        touche.SelectedIndex = Reglages.ToucheDiscord - 6; p.Controls.Add(touche);
        discord.CheckedChanged += delegate { Reglages.CouperDiscord = touche.Enabled = discord.Checked; Reglages.Enregistrer(); };
        touche.Enabled = discord.Checked;
        touche.SelectedIndexChanged += delegate { Reglages.ToucheDiscord = touche.SelectedIndex + 6; Reglages.Enregistrer(); };
        Separer(p, 220);

        CheckBox jeux = Case(p, 232, "Mettre l'outil en pause pendant les jeux protégés (conseillé)", Reglages.PauseJeux);
        Texte(p, 48, 258, 554, 38, "L'outil simule des touches, ce qu'un anti-triche peut prendre pour de la triche. Si tu décoches, le bouton marche en jeu, mais le risque de sanction est pour toi.", 9f, false, Dessin.Ambre);
        Texte(p, 48, 302, 554, 20, "Autres jeux à surveiller, séparés par des virgules (nom dans le Gestionnaire des tâches) :", 9f, false, Dessin.Doux);
        TextBox autres = new TextBox(); autres.SetBounds(48, 324, 554, 26); autres.Text = Reglages.AutresJeux; p.Controls.Add(autres);
        autres.Enabled = jeux.Checked;
        bool retour = false;
        jeux.CheckedChanged += delegate
        {
            if (retour) return;
            if (!jeux.Checked && MessageBox.Show(this, "Sans cette pause, l'outil simulera des touches même quand un anti-triche tourne.\r\n\r\n"
                + "Personne ne peut garantir que ton compte de jeu ne sera pas sanctionné. Désactiver quand même ?", "Jeux protégés",
                MessageBoxButtons.YesNo, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) != DialogResult.Yes)
            { retour = true; jeux.Checked = true; retour = false; return; }
            Reglages.PauseJeux = autres.Enabled = jeux.Checked; Reglages.Enregistrer(); appli.Surveiller();
        };
        autres.Leave += delegate { Reglages.AutresJeux = autres.Text.Trim(); Reglages.Enregistrer(); appli.Surveiller(); };
        Separer(p, 364);

        NumericUpDown fin = Nombre(p, 376, "Écoute après le 2e appui (ms)", "Augmente si ton dernier mot est coupé.", Reglages.FinPhraseMs);
        NumericUpDown muet = Nombre(p, 424, "Puis silence dans Discord (ms)", "Augmente si on entend la fin de tes phrases.", Reglages.MuetApresMs);
        fin.ValueChanged += delegate { Reglages.FinPhraseMs = (int)fin.Value; Reglages.Enregistrer(); };
        muet.ValueChanged += delegate { Reglages.MuetApresMs = (int)muet.Value; Reglages.Enregistrer(); };
        Separer(p, 476);

        CheckBox auto = Case(p, 488, "Lancer au démarrage de Windows", Reglages.AuDemarrage);
        auto.CheckedChanged += delegate { Reglages.AuDemarrage = auto.Checked; };
        Bouton(p, 28, 540, 220, "Valeurs par défaut", delegate
        {
            discord.Checked = true; touche.SelectedIndex = 3; jeux.Checked = true; fin.Value = 350; muet.Value = 250;
        });
    }

    static CheckBox Case(Control p, int y, string t, bool coche)
    {
        CheckBox c = new CheckBox(); c.SetBounds(28, y, 574, 24); c.Text = t; c.Checked = coche;
        c.Font = new Font("Segoe UI", 10f, FontStyle.Bold); c.ForeColor = Dessin.Encre; p.Controls.Add(c);
        return c;
    }
    static NumericUpDown Nombre(Control p, int y, string t, string aide, int valeur)
    {
        Texte(p, 28, y, 400, 20, t, 10f, true, Dessin.Encre); Texte(p, 28, y + 21, 400, 20, aide, 9f, false, Dessin.Doux);
        NumericUpDown n = new NumericUpDown(); n.Minimum = 0; n.Maximum = 2000; n.Increment = 50; n.Value = valeur;
        n.SetBounds(456, y + 6, 146, 26); p.Controls.Add(n);
        return n;
    }

    // ---- 4. Aide ----
    void PageAide(Panel p)
    {
        Titre(p, "Aide", "Commence par la page Tester : elle montre quel élément bloque.");
        RichTextBox r = new RichTextBox(); r.SetBounds(28, 88, 574, 440); r.ReadOnly = true; r.BorderStyle = BorderStyle.None;
        r.BackColor = Dessin.Fond; r.ForeColor = Dessin.Encre; r.DetectUrls = false; r.TabStop = false;
        p.Controls.Add(r);
        Rubrique(r, "Rien ne se passe quand j'appuie",
            "Ta souris garde peut-être ce bouton pour elle : c'est le cas du bouton du pouce des Logitech G502. Dans Logitech G HUB, ouvre Affectations > Touches et glisse F13 sur ce bouton. Reviens ensuite le choisir ici. G HUB doit rester lancé.");
        Rubrique(r, "L'outil est en pause",
            "Un jeu protégé par un anti-triche tourne, parfois en arrière-plan (Roblox par exemple). Quitte-le et attends 3 secondes, ou change l'option dans Réglages.");
        Rubrique(r, "La dictée ne démarre pas",
            "Dans Claude, clique dans le champ de message et fais Ctrl+D. Si rien ne démarre, mets Claude à jour et vérifie le raccourci de dictée dans Réglages > Desktop app.");
        Rubrique(r, "Claude ne m'entend pas, ou aucun texte n'arrive",
            "Lance le test du micro. Vérifie le micro choisi dans Windows (Paramètres > Système > Son > Entrée) et l'autorisation (Paramètres > Confidentialité > Microphone).");
        Rubrique(r, "On m'entend dans Discord",
            "Dans Discord : Paramètres, cherche « keybinds », puis Add a Keybind. Choisis « Push to Mute », clique sur Record Keybind et appuie sur la touche indiquée dans Réglages (F9 par défaut). Ferme ensuite les paramètres : les raccourcis sont coupés tant que la page est ouverte. Il faut être en mode « détection de la voix ».");
        Rubrique(r, "Mon dernier mot est coupé",
            "Augmente « Écoute après le 2e appui » dans Réglages, par pas de 100.");
        Rubrique(r, "Toujours bloqué ?",
            "Clique sur « Copier le diagnostic » et envoie-le à la personne qui t'aide. Il ne contient ni ce que tu dictes, ni tes conversations.");
        r.Select(0, 0);
        Bouton(p, 28, 546, 184, "Copier le diagnostic", delegate { Copier(); });
        Bouton(p, 223, 546, 184, "Ouvrir le journal", delegate { Lancer(Journal.Fichier); });
        Bouton(p, 418, 546, 184, "Notice en ligne", delegate { Lancer(Reglages.Notice); });
    }

    static void Rubrique(RichTextBox r, string titre, string texte)
    {
        r.SelectionFont = new Font("Segoe UI", 10.5f, FontStyle.Bold); r.AppendText(titre + "\n");
        r.SelectionFont = new Font("Segoe UI", 9.5f); r.AppendText(texte + "\n\n");
    }

    void Copier()
    {
        StringBuilder d = new StringBuilder();
        d.AppendLine("Dictée Claude " + Reglages.Version);
        d.AppendLine("Windows : build " + Registry.GetValue(@"HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion", "CurrentBuild", "?"));
        d.AppendLine("Claude Desktop : " + (Fenetre.Trouver() != IntPtr.Zero ? "ouvert" : "introuvable") + " " + VersionClaude());
        d.AppendLine("Bouton : " + Noms.De(Reglages.Choix) + (appli.ToucheRefusee ? " (déjà prise)" : ""));
        d.AppendLine("Micro coupé : " + (Micros.Coupe() ? "oui" : "non"));
        d.AppendLine("Discord : " + (Reglages.Tourne("Discord") ? "lancé" : "non lancé") + ", coupure " + (Reglages.CouperDiscord ? "F" + Reglages.ToucheDiscord : "désactivée"));
        d.AppendLine("Pause pendant les jeux : " + (Reglages.PauseJeux ? "oui" : "non") + (appli.Pause != "" ? ", en pause : " + appli.Pause : ""));
        d.AppendLine("Délais : " + Reglages.FinPhraseMs + " / " + Reglages.MuetApresMs + " ms");
        d.AppendLine().AppendLine("Journal (dernières lignes) :");
        try
        {
            string[] l = System.IO.File.ReadAllLines(Journal.Fichier);
            // Les anciennes versions notaient des noms de boutons de Claude : on les écarte.
            for (int i = Math.Max(0, l.Length - 60); i < l.Length; i++) if (!l[i].Contains("  bouton : ")) d.AppendLine(l[i]);
        }
        catch (Exception) { d.AppendLine("illisible"); }
        try { Clipboard.SetText(d.ToString()); appli.Info("Diagnostic copié : colle-le dans un message", 3500); }
        catch (Exception) { MessageBox.Show(this, "Le presse-papiers est occupé. Réessaie.", "Dictée Claude"); }
    }

    static string VersionClaude()
    {
        try
        {
            uint pid; Win.GetWindowThreadProcessId(Fenetre.Trouver(), out pid);
            using (Process p = Process.GetProcessById((int)pid)) return p.MainModule.FileVersionInfo.FileVersion;
        }
        catch (Exception) { return ""; }
    }
}

// Mesure le niveau du micro par défaut. Le son reste en mémoire et n'est jamais enregistré.
class NiveauMicro
{
    const int Taille = 1600, Entete = 48;                        // 50 ms à 16 kHz, 16 bits, mono
    readonly IntPtr[] blocs = new IntPtr[4];
    IntPtr h = IntPtr.Zero;
    public bool Actif { get { return h != IntPtr.Zero; } }

    public bool Demarrer()
    {
        byte[] f = new byte[18];                                 // WAVEFORMATEX
        BitConverter.GetBytes((short)1).CopyTo(f, 0); BitConverter.GetBytes((short)1).CopyTo(f, 2);
        BitConverter.GetBytes(16000).CopyTo(f, 4); BitConverter.GetBytes(32000).CopyTo(f, 8);
        BitConverter.GetBytes((short)2).CopyTo(f, 12); BitConverter.GetBytes((short)16).CopyTo(f, 14);
        if (Win.waveInOpen(out h, 0xFFFFFFFF, f, IntPtr.Zero, IntPtr.Zero, 0) != 0) { h = IntPtr.Zero; return false; }
        for (int i = 0; i < blocs.Length; i++)
        {
            IntPtr b = blocs[i] = Marshal.AllocHGlobal(Entete + Taille);
            for (int j = 0; j < Entete + Taille; j += 8) Marshal.WriteInt64(b, j, 0);
            Marshal.WriteIntPtr(b, 0, new IntPtr(b.ToInt64() + Entete)); Marshal.WriteInt32(b, 8, Taille);
            Win.waveInPrepareHeader(h, b, Entete); Win.waveInAddBuffer(h, b, Entete);
        }
        if (Win.waveInStart(h) == 0) return true;
        Arreter();
        return false;
    }

    public int Lire()
    {
        int pic = 0;
        foreach (IntPtr b in blocs)
        {
            if ((Marshal.ReadInt32(b, 24) & 1) == 0) continue;   // pas encore rempli
            int n = Marshal.ReadInt32(b, 12);
            for (int i = 0; i + 1 < n; i += 2) pic = Math.Max(pic, Math.Abs((int)Marshal.ReadInt16(b, Entete + i)));
            Win.waveInAddBuffer(h, b, Entete);
        }
        return pic * 100 / 32768;
    }

    public void Arreter()
    {
        if (h == IntPtr.Zero) return;
        Win.waveInReset(h);
        for (int i = 0; i < blocs.Length; i++)
            if (blocs[i] != IntPtr.Zero) { Win.waveInUnprepareHeader(h, blocs[i], Entete); Marshal.FreeHGlobal(blocs[i]); blocs[i] = IntPtr.Zero; }
        Win.waveInClose(h); h = IntPtr.Zero;
    }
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
    [DllImport("winmm.dll")] public static extern int waveInOpen(out IntPtr h, uint micro, byte[] format, IntPtr rappel, IntPtr donnees, uint mode);
    [DllImport("winmm.dll")] public static extern int waveInPrepareHeader(IntPtr h, IntPtr bloc, int taille);
    [DllImport("winmm.dll")] public static extern int waveInUnprepareHeader(IntPtr h, IntPtr bloc, int taille);
    [DllImport("winmm.dll")] public static extern int waveInAddBuffer(IntPtr h, IntPtr bloc, int taille);
    [DllImport("winmm.dll")] public static extern int waveInStart(IntPtr h);
    [DllImport("winmm.dll")] public static extern int waveInReset(IntPtr h);
    [DllImport("winmm.dll")] public static extern int waveInClose(IntPtr h);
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
