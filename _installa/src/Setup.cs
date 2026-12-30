// All For One: Retail - installazione guidata per WoW Retail.
// Compilato con il csc di .NET Framework 4 (C# 5): niente sintassi recente.
// L'add-on è dentro il programma (risorsa "addon.zip"). Le versioni nuove le
// prende aggiorna.ps1 da GitHub; gli altri add-on arrivano da CurseForge con la
// chiave di chi installa. Senza chiave si installa solo All For One: Retail.
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Reflection;
using System.Security;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Forms;
using Microsoft.Win32;

namespace RetailBetaSetup
{
	static class Program
	{
		// Il nome provvisorio sta solo qui (e in build.ps1 per il file).
		public const string Title = "All For One: Retail";
		public const string Folder = "RetailBeta";

		[STAThread]
		static int Main()
		{
			ServicePointManager.SecurityProtocol = (SecurityProtocolType)3072; // TLS 1.2
			Application.EnableVisualStyles();
			Application.SetCompatibleTextRenderingDefault(false);
			string[] args = Environment.GetCommandLineArgs();
			// Solo per lo sviluppo: salva ogni passo come immagine.
			if (args.Length > 2 && args[1] == "--anteprima") { new Wizard().Snapshots(args[2]); return 0; }
			// Solo per lo sviluppo: installa in una cartella finta, senza operazioni pianificate; con "rete" cerca anche novità.
			if (args.Length > 2 && args[1] == "--prova")
			{
				try { return new Installer(args[2], null).Run(null, args.Length > 3, false) ? 0 : 2; }
				catch (Exception ex) { File.WriteAllText(Path.Combine(args[2], "errore.txt"), ex.ToString()); return 1; }
			}
			// Solo per lo sviluppo: scrive l'operazione pianificata in un file, senza registrarla.
			if (args.Length > 3 && args[1] == "--attivita") { File.WriteAllText(args[2], Installer.TaskXml(args[3], args.Length > 4), Encoding.Unicode); return 0; }
			Application.Run(new Wizard());
			return 0;
		}
	}

	static class Ui
	{
		public static readonly Color Bg = Color.FromArgb(17, 17, 20);
		public static readonly Color Side = Color.FromArgb(11, 11, 13);
		public static readonly Color Card = Color.FromArgb(28, 27, 31);
		public static readonly Color Edge = Color.FromArgb(62, 56, 44);
		public static readonly Color Gold = Color.FromArgb(255, 209, 0);
		public static readonly Color GoldDark = Color.FromArgb(140, 106, 30);
		public static readonly Color Text = Color.FromArgb(240, 236, 226);
		public static readonly Color Muted = Color.FromArgb(160, 154, 142);
		public static readonly Color Ok = Color.FromArgb(96, 214, 110);
		public static readonly Color Bad = Color.FromArgb(255, 112, 96);

		public static Label Text1(Control parent, string text, int x, int y, int w, int h, float size, Color color, bool bold)
		{
			var l = new Label { Text = text, Location = new Point(x, y), Size = new Size(w, h), ForeColor = color, BackColor = Color.Transparent,
				Font = new Font(bold ? "Segoe UI Semibold" : "Segoe UI", size) };
			parent.Controls.Add(l);
			return l;
		}
	}

	// Pulsante piatto: oro pieno per l'azione principale, bordo per le altre.
	class FlatBtn : Button
	{
		readonly bool primary;
		bool over;
		public FlatBtn(string text, int width, bool primary)
		{
			this.primary = primary;
			Text = text;
			Size = new Size(width, 34);
			FlatStyle = FlatStyle.Flat;
			FlatAppearance.BorderSize = 0;
			Font = new Font("Segoe UI Semibold", 10f);
			Cursor = Cursors.Hand;
			SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true);
		}
		protected override void OnMouseEnter(EventArgs e) { over = true; Invalidate(); base.OnMouseEnter(e); }
		protected override void OnMouseLeave(EventArgs e) { over = false; Invalidate(); base.OnMouseLeave(e); }
		protected override void OnPaint(PaintEventArgs e)
		{
			var g = e.Graphics;
			var r = new Rectangle(0, 0, Width - 1, Height - 1);
			g.Clear(Parent == null ? Ui.Bg : Parent.BackColor);
			Color fill = !Enabled ? Ui.Card : primary ? (over ? Color.FromArgb(255, 224, 80) : Ui.Gold) : (over ? Color.FromArgb(44, 41, 38) : Ui.Card);
			using (var b = new SolidBrush(fill)) g.FillRectangle(b, r);
			using (var p = new Pen(!Enabled ? Ui.Edge : primary ? Ui.Gold : (Focused || over ? Ui.Gold : Ui.GoldDark))) g.DrawRectangle(p, r);
			if (primary && Focused && Enabled) using (var p = new Pen(Ui.Bg)) g.DrawRectangle(p, 2, 2, Width - 5, Height - 5);
			TextRenderer.DrawText(g, Text, Font, r, !Enabled ? Ui.Muted : primary ? Color.FromArgb(28, 22, 4) : Ui.Text,
				TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
		}
	}

	// Colonna a sinistra: icona, nome e passi con la spunta su quelli fatti.
	class Steps : Panel
	{
		public string[] Names;
		public int Current;
		public Image Logo;
		public string Version = "";
		public Steps() { DoubleBuffered = true; BackColor = Ui.Side; }
		protected override void OnPaint(PaintEventArgs e)
		{
			var g = e.Graphics;
			g.SmoothingMode = SmoothingMode.AntiAlias;
			g.InterpolationMode = InterpolationMode.HighQualityBicubic;
			using (var glow = new LinearGradientBrush(new Rectangle(0, 0, Width, 170), Color.FromArgb(58, 44, 10), Ui.Side, 90f)) g.FillRectangle(glow, 0, 0, Width, 169);
			if (Logo != null) g.DrawImage(Logo, 24, 26, 56, 56);
			using (var f = new Font("Segoe UI Semibold", 15f)) TextRenderer.DrawText(g, Program.Title, f, new Point(20, 92), Ui.Gold);
			using (var f = new Font("Segoe UI", 9f)) TextRenderer.DrawText(g, "per WoW Retail  " + Version, f, new Point(22, 120), Ui.Muted);
			for (int i = 0; i < Names.Length; i++)
			{
				int y = 178 + i * 44;
				bool done = i < Current, now = i == Current;
				if (i < Names.Length - 1) using (var p = new Pen(done ? Ui.GoldDark : Color.FromArgb(44, 42, 40), 2)) g.DrawLine(p, 35, y + 24, 35, y + 44);
				var c = new Rectangle(24, y, 22, 22);
				if (now) using (var b = new SolidBrush(Ui.Gold)) g.FillEllipse(b, c);
				else using (var p = new Pen(done ? Ui.Gold : Color.FromArgb(80, 76, 70), 1.6f)) g.DrawEllipse(p, c);
				if (done) using (var p = new Pen(Ui.Gold, 2f)) g.DrawLines(p, new[] { new Point(30, y + 11), new Point(34, y + 15), new Point(41, y + 7) });
				else using (var f = new Font("Segoe UI Semibold", 8.5f)) TextRenderer.DrawText(g, (i + 1).ToString(), f, c, now ? Color.FromArgb(28, 22, 4) : Ui.Muted, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
				using (var f = new Font(now ? "Segoe UI Semibold" : "Segoe UI", 10f)) TextRenderer.DrawText(g, Names[i], f, new Point(56, y + 2), now ? Ui.Text : done ? Ui.Gold : Ui.Muted);
			}
			using (var p = new Pen(Ui.Edge)) g.DrawLine(p, Width - 1, 0, Width - 1, Height);
		}
	}

	class Wizard : Form
	{
		const string KeySite = "https://console.curseforge.com/";
		readonly string[] names = { "Benvenuto", "Cartella", "Altri add-on", "Installazione", "Fatto" };
		readonly Panel[] pages = new Panel[5];
		readonly Steps side;
		readonly Button btnBack, btnNext;
		int step;
		string retailDir;
		TextBox txtFolder, txtKey, txtLog;
		Label lblFolder, lblKey, lblFound, lblDone, lblRest;
		readonly List<Control> doneRows = new List<Control>();
		LinkLabel lnkHand;
		RadioButton optAll, optOnly;
		CheckBox chkAuto;
		ProgressBar bar;
		bool keyOk, installed, updating;

		public Wizard()
		{
			Text = Program.Title + " - installazione";
			ClientSize = new Size(760, 480);
			FormBorderStyle = FormBorderStyle.FixedSingle;
			MaximizeBox = false;
			StartPosition = FormStartPosition.CenterScreen;
			BackColor = Ui.Bg;
			ForeColor = Ui.Text;
			Font = new Font("Segoe UI", 10f);
			side = new Steps { Dock = DockStyle.Left, Width = 200, Names = names, Version = Installer.EmbeddedVersion() };
			try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }
			using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("logo.png"))
				if (s != null) { side.Logo = new Bitmap(s); }
			Controls.Add(side);

			btnNext = new FlatBtn("Avanti", 130, true) { Location = new Point(606, 428) };
			btnNext.Click += delegate { Next(); };
			btnBack = new FlatBtn("Indietro", 100, false) { Location = new Point(496, 428) };
			btnBack.Click += delegate { if (step > 0) Go(step - 1); };
			Controls.Add(btnNext);
			Controls.Add(btnBack);
			AcceptButton = btnNext;
			for (int i = 0; i < pages.Length; i++)
			{
				pages[i] = new Panel { Location = new Point(200, 0), Size = new Size(560, 416), BackColor = Ui.Bg, Visible = false };
				Controls.Add(pages[i]);
			}
			BuildWelcome(pages[0]);
			BuildFolder(pages[1]);
			BuildAddons(pages[2]);
			BuildInstall(pages[3]);
			BuildDone(pages[4]);
			AutoDetect();
			DetectExisting();
			Go(0);
		}

		static void Head(Panel p, string title, string sub)
		{
			Ui.Text1(p, title, 30, 28, 500, 36, 18f, Ui.Text, true);
			Ui.Text1(p, sub, 32, 68, 496, 44, 10f, Ui.Muted, false);
		}

		// ------------------------------------------------------------ Passi

		void BuildWelcome(Panel p)
		{
			Head(p, "Un'interfaccia più pulita per Retail", "Lo stile resta quello di Blizzard, ma ogni pezzo si accende e si spegne con una spunta.");
			string[,] items = {
				{ "Mappa e barre delle magie", "Zone inesplorate, dungeon, ricerca. Pulsanti moderni." },
				{ "Combattimento", "Danni, minaccia, cure al click, controllo prima del pull." },
				{ "Oggetti", "Borse per categoria, vendita, riparazione, comparatore." },
				{ "Talenti", "Che cosa prendere livello per livello e le build più usate." },
			};
			for (int i = 0; i < 4; i++)
			{
				var c = new Panel { Location = new Point(32 + (i % 2) * 252, 126 + (i / 2) * 92), Size = new Size(240, 80), BackColor = Ui.Card };
				c.Controls.Add(new Panel { Location = new Point(0, 0), Size = new Size(3, 80), BackColor = Ui.GoldDark });
				Ui.Text1(c, items[i, 0], 14, 10, 220, 20, 10f, Ui.Gold, true);
				Ui.Text1(c, items[i, 1], 14, 32, 218, 42, 9f, Ui.Text, false);
				p.Controls.Add(c);
			}
			lblFound = Ui.Text1(p, "Chiudi WoW prima di continuare. Non servono permessi di amministratore.", 32, 324, 496, 60, 9.5f, Ui.Muted, false);
		}

		void BuildFolder(Panel p)
		{
			Head(p, "Dove si trova WoW?", "Serve la cartella _retail_, quella con dentro Wow.exe. Va bene anche la cartella World of Warcraft.");
			txtFolder = Field(p, 32, 130, 384);
			txtFolder.TextChanged += delegate { CheckFolder(txtFolder.Text); };
			var browse = new FlatBtn("Sfoglia...", 100, false) { Location = new Point(428, 126) };
			browse.Click += delegate
			{
				using (var d = new FolderBrowserDialog())
				{
					d.Description = "Scegli la cartella World of Warcraft oppure _retail_";
					if (d.ShowDialog(this) == DialogResult.OK) txtFolder.Text = d.SelectedPath;
				}
			};
			p.Controls.Add(browse);
			lblFolder = Ui.Text1(p, "", 32, 172, 496, 44, 10f, Ui.Muted, false);
			Ui.Text1(p, "Di solito è C:\\Program Files (x86)\\World of Warcraft\\_retail_", 32, 226, 496, 24, 9f, Ui.Muted, false);
		}

		void BuildAddons(Panel p)
		{
			Head(p, "Vuoi anche gli altri add-on?", "Rari, missioni mondiali, mappa, Mitica+ e talenti arrivano da soli. Quelli per boss e asta vanno presi a mano: alla fine trovi i link.");
			optAll = Radio(p, "Sì, scarica anche quelli", 118);
			optOnly = Radio(p, "No, solo " + Program.Title, 292);
			Ui.Text1(p, "Potrai aggiungerli quando vuoi rilanciando questo programma.", 52, 318, 470, 22, 9f, Ui.Muted, false);
			Ui.Text1(p, "Arrivano da CurseForge, che chiede una chiave personale e gratuita: apri il sito, accedi, scegli \"API keys\" e copia la tua chiave qui.", 52, 146, 470, 40, 9f, Ui.Muted, false);
			var site = new FlatBtn("Apri CurseForge", 130, false) { Location = new Point(54, 192) };
			site.Click += delegate { try { Process.Start(KeySite); } catch { } };
			p.Controls.Add(site);
			txtKey = Field(p, 196, 196, 220);
			txtKey.UseSystemPasswordChar = true;
			txtKey.TextChanged += delegate { keyOk = false; lblKey.Text = ""; if (txtKey.Text != "") optAll.Checked = true; };
			var verify = new FlatBtn("Verifica", 100, false) { Location = new Point(428, 192) };
			verify.Click += delegate { VerifyKey(); };
			p.Controls.Add(verify);
			lblKey = Ui.Text1(p, "", 54, 228, 474, 34, 9f, Ui.Muted, false);
			chkAuto = new CheckBox { Text = "Tieni tutto aggiornato da solo", Checked = true, Location = new Point(34, 356), Size = new Size(494, 24), ForeColor = Ui.Text, Font = new Font("Segoe UI Semibold", 10.5f) };
			p.Controls.Add(chkAuto);
			Ui.Text1(p, "Una volta al giorno e all'accesso a Windows. Vale anche per " + Program.Title + ".", 52, 382, 470, 20, 9f, Ui.Muted, false);
			Ui.Text1(p, "La chiave resta solo su questo PC. Non passarla ad altri.", 52, 262, 470, 20, 9f, Ui.Muted, false);
			optOnly.Checked = true;
		}

		void BuildInstall(Panel p)
		{
			Head(p, "Installazione", "Lascia aperta questa finestra: al primo scaricamento ci vuole qualche minuto.");
			bar = new ProgressBar { Location = new Point(32, 116), Size = new Size(496, 8) };
			p.Controls.Add(bar);
			txtLog = new TextBox { Location = new Point(32, 138), Size = new Size(496, 262), Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical,
				BackColor = Ui.Card, ForeColor = Ui.Text, BorderStyle = BorderStyle.None, Font = new Font("Consolas", 9f), TabStop = false };
			p.Controls.Add(txtLog);
		}

		void BuildDone(Panel p)
		{
			lblDone = Ui.Text1(p, "Tutto pronto", 30, 28, 500, 36, 18f, Ui.Text, true);
			lblRest = Ui.Text1(p, "", 32, 68, 496, 44, 10f, Ui.Muted, false);
			string[] lines = {
				"Apri WoW. Se era aperto, chiudilo del tutto e riaprilo.",
				"Nella schermata dei personaggi premi AddOns e lascia attivo " + Program.Title + ".",
				"In gioco il menu si apre da solo la prima volta. Poi: /afo o il pulsante sulla minimappa.",
				"Le impostazioni di un amico? Menu, Copia o incolla, e incolli il suo codice.",
			};
			for (int i = 0; i < lines.Length; i++)
			{
				doneRows.Add(Ui.Text1(p, (i + 1).ToString(), 34, 124 + i * 50, 24, 28, 14f, Ui.Gold, true));
				doneRows.Add(Ui.Text1(p, lines[i], 64, 127 + i * 50, 460, 44, 10f, Ui.Text, false));
			}
			var open = new FlatBtn("Apri la cartella degli add-on", 220, false) { Location = new Point(32, 340) };
			open.Click += delegate { try { Process.Start(Path.Combine(retailDir, @"Interface\AddOns")); } catch { } };
			p.Controls.Add(open);
			lnkHand = new LinkLabel { Location = new Point(32, 114), Size = new Size(496, 62), Font = new Font("Segoe UI", 10f), ForeColor = Ui.Muted,
				LinkColor = Ui.Gold, ActiveLinkColor = Ui.Text, VisitedLinkColor = Ui.Gold, BackColor = Color.Transparent, Visible = false };
			lnkHand.LinkClicked += delegate(object s, LinkLabelLinkClickedEventArgs e)
			{
				e.Link.Visited = true;
				try { Process.Start((string)e.Link.LinkData); } catch { }
			};
			p.Controls.Add(lnkHand);
			doneRows.Add(open);
		}

		// Gli add-on che l'autore non lascia scaricare: un link ciascuno, e il resto della pagina scende.
		void ShowByHand(List<string[]> items)
		{
			if (items.Count == 0 || lnkHand.Visible) return;
			lnkHand.Links.Clear();
			var text = new StringBuilder();
			var spots = new List<int>();
			foreach (var i in items)
			{
				if (text.Length > 0) text.Append(",  ");
				spots.Add(text.Length);
				text.Append(i[0]);
			}
			lnkHand.Text = text.ToString();
			lnkHand.Links.Clear();
			for (int i = 0; i < items.Count; i++) lnkHand.Links.Add(spots[i], items[i][0].Length, items[i][1]);
			lnkHand.Visible = true;
			for (int i = 0; i < doneRows.Count; i++) doneRows[i].Top += 62 - i / 2 * 5;
		}

		static TextBox Field(Panel p, int x, int y, int w)
		{
			var t = new TextBox { Location = new Point(x, y), Width = w, BackColor = Ui.Card, ForeColor = Ui.Text, BorderStyle = BorderStyle.FixedSingle, Font = new Font("Segoe UI", 10.5f) };
			p.Controls.Add(t);
			return t;
		}

		static RadioButton Radio(Panel p, string text, int y)
		{
			var r = new RadioButton { Text = text, Location = new Point(34, y), Size = new Size(494, 26), ForeColor = Ui.Text, Font = new Font("Segoe UI Semibold", 10.5f) };
			p.Controls.Add(r);
			return r;
		}

		// ------------------------------------------------------- Navigazione

		void Go(int i)
		{
			step = i;
			for (int p = 0; p < pages.Length; p++) pages[p].Visible = p == i;
			side.Current = i;
			side.Invalidate();
			btnBack.Visible = i == 1 || i == 2;
			btnNext.Text = i == 2 ? "Installa" : i == 4 ? "Chiudi" : "Avanti";
			btnNext.Enabled = i != 3;
			if (i == 3) Start();
		}

		void Next()
		{
			if (step == 1 && !CheckFolder(txtFolder.Text)) { txtFolder.Focus(); return; }
			if (step == 2 && optAll.Checked && !keyOk && !VerifyKey()) return;
			if (step == 2 && GameRunning()) return;
			if (step == 4) { Close(); return; }
			if (step == 3 && !installed) { Start(); return; }
			Go(step + 1);
		}

		bool GameRunning()
		{
			if (Process.GetProcessesByName("Wow").Length == 0) return false;
			return MessageBox.Show(this, "WoW è aperto. I file nuovi si vedono solo dopo averlo chiuso e riaperto.\n\nContinuo lo stesso?", Program.Title,
				MessageBoxButtons.YesNo, MessageBoxIcon.Information) != DialogResult.Yes;
		}

		void DetectExisting()
		{
			if (retailDir == null) return;
			string mineDir = Path.Combine(retailDir, @"Interface\AddOns\" + Program.Folder), old = Installer.VersionOf(mineDir);
			string kf = Installer.KeyFile(retailDir);
			if (File.Exists(kf))
			{
				txtKey.Text = File.ReadAllText(kf).Trim();
				lblKey.Text = "Ho trovato la chiave dell'altra volta.";
			}
			if (old == null) return;
			updating = true;
			// Fino alla 0.4.4 la spunta era spenta in partenza: da lì in poi vale quello che ha scelto l'utente.
			Version had;
			chkAuto.Checked = Installer.TaskExists() || !Version.TryParse(old, out had) || had < new Version(0, 4, 5) || Directory.Exists(Path.Combine(mineDir, ".git"));
			lblFound.ForeColor = Ui.Ok;
			string mine = Installer.EmbeddedVersion();
			lblFound.Text = "Hai già la versione " + old + (old == mine ? ": la reinstallo" : ": la porto alla " + mine) + ". Le tue impostazioni restano. Chiudi WoW prima di continuare.";
		}

		// ------------------------------------------------------ Cartella WoW

		static string Normalize(string path)
		{
			if (string.IsNullOrEmpty(path)) return null;
			try
			{
				path = path.Trim().Trim('"').TrimEnd('\\', '/');
				if (!Directory.Exists(path)) return null;
				string sub = Path.Combine(path, "_retail_");
				if (Directory.Exists(sub)) return sub;
				// Scelta _retail_ oppure una cartella al suo interno.
				for (string dir = path; dir != null; dir = Path.GetDirectoryName(dir))
					if (Path.GetFileName(dir).Equals("_retail_", StringComparison.OrdinalIgnoreCase)) return dir;
			}
			catch { }
			return null;
		}

		bool CheckFolder(string path)
		{
			string f = Normalize(path);
			bool ok = f != null && File.Exists(Path.Combine(f, "Wow.exe"));
			if (ok) retailDir = f;
			lblFolder.ForeColor = ok ? Ui.Ok : Ui.Bad;
			lblFolder.Text = ok ? "Trovata: " + f : string.IsNullOrEmpty(path) ? "Non l'ho trovata da solo: sceglila con Sfoglia." : "Qui WoW Retail non c'è (manca _retail_\\Wow.exe).";
			return ok;
		}

		void AutoDetect()
		{
			var guesses = new List<string> { AppDomain.CurrentDomain.BaseDirectory };
			try
			{
				foreach (string k in new[] { @"SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft", @"SOFTWARE\Blizzard Entertainment\World of Warcraft" })
					using (var r = Registry.LocalMachine.OpenSubKey(k))
					{
						var v = r == null ? null : r.GetValue("InstallPath") as string;
						if (!string.IsNullOrEmpty(v)) guesses.Add(Path.GetDirectoryName(v.TrimEnd('\\')));
					}
			}
			catch { }
			foreach (var d in DriveInfo.GetDrives())
			{
				if (d.DriveType != DriveType.Fixed) continue;
				foreach (string rel in new[] { @"Program Files (x86)\World of Warcraft", @"Program Files\World of Warcraft", "World of Warcraft",
					@"Games\World of Warcraft", @"Giochi\World of Warcraft", @"Battle.net\World of Warcraft" })
					guesses.Add(Path.Combine(d.RootDirectory.FullName, rel));
			}
			foreach (string g in guesses)
			{
				string f = Normalize(g);
				if (f != null && File.Exists(Path.Combine(f, "Wow.exe"))) { txtFolder.Text = f; return; }
			}
			CheckFolder("");
		}

		// -------------------------------------------------------- Chiave CF

		// Toglie spazi, a capo e caratteri invisibili che a volte arrivano col copia e incolla.
		static string CleanKey(string s) { return Regex.Replace(s ?? "", "[^\\x21-\\x7e]", "").Trim('"', '\''); }

		bool VerifyKey()
		{
			string key = CleanKey(txtKey.Text);
			if (key != txtKey.Text) txtKey.Text = key;
			string why = null;
			if (key.Length < 20) why = "Incolla la tua chiave di CurseForge, oppure scegli \"No, solo " + Program.Title + "\".";
			else
			{
				Cursor = Cursors.WaitCursor;
				try
				{
					var req = (HttpWebRequest)WebRequest.Create("https://api.curseforge.com/v1/games/1");
					req.Headers["x-api-key"] = key;
					req.Accept = "application/json";
					req.UserAgent = "Addon-Setup";
					req.Timeout = 20000;
					using (var resp = (HttpWebResponse)req.GetResponse()) keyOk = resp.StatusCode == HttpStatusCode.OK;
				}
				catch (WebException ex)
				{
					var r = ex.Response as HttpWebResponse;
					int code = r == null ? 0 : (int)r.StatusCode;
					why = code == 401 || code == 403 ? "CurseForge rifiuta questa chiave: copiala di nuovo per intero da \"API keys\"."
						: code != 0 ? "CurseForge risponde con un errore (" + code + "). Riprova tra qualche minuto."
						: "Non riesco a collegarmi a CurseForge: controlla connessione, antivirus e firewall.";
				}
				catch (Exception ex) { why = "Errore durante la verifica: " + ex.Message; }
				finally { Cursor = Cursors.Default; }
			}
			lblKey.ForeColor = keyOk ? Ui.Ok : Ui.Bad;
			lblKey.Text = keyOk ? "La chiave funziona." : why;
			return keyOk;
		}

		// ------------------------------------------------------ Installazione

		void Log(string s)
		{
			if (InvokeRequired) { BeginInvoke(new Action<string>(Log), s); return; }
			txtLog.AppendText(s + "\r\n");
		}

		void Start()
		{
			txtLog.Clear();
			btnNext.Enabled = false;
			btnBack.Visible = false;
			bar.Style = ProgressBarStyle.Marquee;
			string key = optAll.Checked ? CleanKey(txtKey.Text) : null, error = null;
			bool auto = chkAuto.Checked, complete = true;
			var inst = new Installer(retailDir, Log);
			var w = new BackgroundWorker();
			w.DoWork += delegate
			{
				try { complete = inst.Run(key, auto, true); }
				catch (Exception ex) { error = ex.Message; }
			};
			w.RunWorkerCompleted += delegate
			{
				bar.Style = ProgressBarStyle.Continuous;
				bar.Value = error == null ? 100 : 0;
				installed = error == null;
				btnNext.Enabled = true;
				if (error != null)
				{
					Log("");
					Log("Non riuscito: " + error);
					btnNext.Text = "Riprova";
					btnBack.Visible = true;
					return;
				}
				lblDone.Text = updating ? "Aggiornato" : "Tutto pronto";
				lblRest.Text = Summary(inst.Installed(), key != null, complete, inst.Scheduled, inst.ByHand.Count);
				ShowByHand(inst.ByHand);
				// Con gli altri add-on resta il resoconto da leggere.
				if (key == null) Go(4); else { Log(""); Log("Fatto. Premi Avanti."); };
			};
			w.RunWorkerAsync();
		}

		static string Summary(string version, bool others, bool complete, bool auto, int byHand)
		{
			// Due righe al massimo.
			string s = Program.Title + " " + version + " è installato";
			if (others && !complete) return s + ". Qualche add-on non è arrivato: rilancia più tardi." + (byHand > 0 ? " Questi vanno presi a mano:" : "");
			s += auto ? " e si aggiorna da solo." : ".";
			if (!others) return s;
			return s + (byHand > 0 ? " Gli altri add-on pure, tranne questi: clicca il nome, oppure usa l'app di CurseForge." : " Gli altri add-on pure.");
		}

		public void Snapshots(string dir)
		{
			Directory.CreateDirectory(dir);
			StartPosition = FormStartPosition.Manual;
			Location = new Point(-4000, -4000);
			ShowInTaskbar = false;
			Show();
			txtKey.Text = "";
			for (int n = 0; n <= pages.Length; n++)
			{
				int i = Math.Min(n, pages.Length - 1);
				step = i;
				side.Current = i;
				for (int p = 0; p < pages.Length; p++) pages[p].Visible = p == i;
				btnBack.Visible = i == 1 || i == 2;
				btnNext.Text = i == 2 ? "Installa" : i == 4 ? "Chiudi" : "Avanti";
				if (i == 3) { bar.Value = 60; txtLog.Text = Program.Title + " " + Installer.EmbeddedVersion() + "\r\n  installato\r\nAltri add-on\r\n  BugSack installato"; }
				if (n == 4) lblRest.Text = Summary(Installer.EmbeddedVersion(), false, true, true, 0);
				if (n == 5)
				{
					var all = new List<string[]>();
					foreach (string a in new[] { "Leatrix Maps", "GatherMate2", "Deadly Boss Mods", "DBM - Dungeon e scorribande", "Mythic Dungeon Tools", "Platynator", "Auctionator" })
						all.Add(new[] { a, "https://www.curseforge.com/wow/addons" });
					lblRest.Text = Summary(Installer.EmbeddedVersion(), true, true, true, all.Count);
					ShowByHand(all);
				}
				side.Refresh();
				Application.DoEvents();
				using (var bmp = new Bitmap(Width, Height))
				{
					DrawToBitmap(bmp, new Rectangle(0, 0, Width, Height));
					bmp.Save(Path.Combine(dir, "passo" + (n + 1) + ".png"));
				}
			}
		}
	}

	class Installer
	{
		// Nome interno: resta quello di prima, così chi aggiorna non si ritrova due attività.
		const string TaskName = "Retail Beta - aggiorna add-on";
		readonly string retail;
		readonly Action<string> log;
		public bool Scheduled;
		// Nome e pagina degli add-on da prendere a mano.
		public readonly List<string[]> ByHand = new List<string[]>();

		public Installer(string retail, Action<string> log) { this.retail = retail; this.log = log ?? delegate { }; }

		public static string KeyFile(string retail) { return Path.Combine(retail, @"RetailBeta-Updater\curseforge.key"); }
		public static bool TaskExists() { return RunProgram("schtasks.exe", "/Query /TN \"" + TaskName + "\"", null) == 0; }

		static string ReadVersion(TextReader r)
		{
			for (string l = r.ReadLine(); l != null; l = r.ReadLine())
				if (l.StartsWith("## Version:")) return l.Substring(11).Trim();
			return "?";
		}

		public static string VersionOf(string folder)
		{
			string toc = Path.Combine(folder, Program.Folder + ".toc");
			if (!File.Exists(toc)) return null;
			using (var r = new StreamReader(toc)) return ReadVersion(r);
		}

		static Stream Package() { return Assembly.GetExecutingAssembly().GetManifestResourceStream("addon.zip"); }

		public static string EmbeddedVersion()
		{
			using (var s = Package())
			using (var z = new ZipArchive(s))
			using (var r = new StreamReader(z.GetEntry(Program.Folder + "/" + Program.Folder + ".toc").Open())) return ReadVersion(r);
		}

		public string Installed() { return VersionOf(Path.Combine(retail, @"Interface\AddOns\" + Program.Folder)) ?? EmbeddedVersion(); }

		// key null: solo il nostro add-on. auto: cerca subito una versione più nuova e poi ogni giorno.
		// tasks false: non tocca le operazioni pianificate. Risponde false se qualcosa non è arrivato.
		public bool Run(string key, bool auto, bool tasks)
		{
			string addons = Path.Combine(retail, @"Interface\AddOns");
			Directory.CreateDirectory(addons);
			log(Program.Title + " " + EmbeddedVersion());
			InstallAddon(addons);

			string updater = Path.Combine(retail, "RetailBeta-Updater");
			string script = Path.Combine(updater, "aggiorna.ps1");
			bool complete = true;
			if (key != null || auto)
			{
				Directory.CreateDirectory(updater);
				File.Copy(Path.Combine(addons, Program.Folder + @"\_aggiorna\aggiorna.ps1"), script, true);
				if (key != null) File.WriteAllText(KeyFile(retail), key, new UTF8Encoding(false));
				log(key == null ? "Cerco una versione più nuova" : "Altri add-on (qualche minuto la prima volta)");
				complete = RunProgram("powershell.exe", "-NoProfile -ExecutionPolicy Bypass -File " + ScriptArgs(script, key == null), log) == 0;
				if (!complete) log("  Qualcosa non è andato. Il registro è in " + Path.Combine(updater, "update.log"));
				if (key != null) ReadByHand(Path.Combine(updater, "da-mettere-a-mano.txt"));
			}
			if (!tasks) return complete;
			if (auto) log((Scheduled = Schedule(updater, script, key == null)) ? "Aggiornamento automatico attivo" : "Aggiornamento automatico non riuscito: rilancia questo programma quando vuoi aggiornare");
			else if (TaskExists() && RunProgram("schtasks.exe", "/Delete /TN \"" + TaskName + "\" /F", null) == 0) log("Aggiornamento automatico tolto");
			return complete;
		}

		static string ScriptArgs(string script, bool solo) { return "\"" + script + "\"" + (solo ? " -Solo" : ""); }

		// Righe "nome  pagina" scritte da aggiorna.ps1.
		void ReadByHand(string file)
		{
			if (!File.Exists(file)) return;
			foreach (string l in File.ReadAllLines(file))
			{
				var m = Regex.Match(l, @"^(.+?)  (https://www\.curseforge\.com/\S+)$");
				if (m.Success) ByHand.Add(new[] { m.Groups[1].Value, m.Groups[2].Value });
			}
		}

		void InstallAddon(string addons)
		{
			string dst = Path.Combine(addons, Program.Folder);
			if (Directory.Exists(Path.Combine(dst, ".git"))) { log("  copia di sviluppo: la lascio com'è"); return; }
			// Si prepara accanto e si scambia tutta insieme; se fallisce torna la vecchia.
			string tmp = Path.Combine(addons, ".rb-setup-" + Guid.NewGuid().ToString("N"));
			string old = Path.Combine(tmp, "vecchia");
			Directory.CreateDirectory(tmp);
			try
			{
				using (var s = Package())
				using (var z = new ZipArchive(s)) z.ExtractToDirectory(Path.Combine(tmp, "nuova"));
				bool had = Directory.Exists(dst);
				if (had) Directory.Move(dst, old);
				try { Directory.Move(Path.Combine(tmp, @"nuova\" + Program.Folder), dst); }
				catch { if (had) Directory.Move(old, dst); throw; }
				log("  installato in " + dst);
			}
			catch (IOException) { throw new Exception("la cartella dell'add-on è in uso. Chiudi WoW e riprova."); }
			catch (UnauthorizedAccessException) { throw new Exception("Windows non permette di scrivere in " + addons + ". Chiudi WoW e riprova."); }
			finally { try { if (Directory.Exists(dst)) Directory.Delete(tmp, true); } catch { } }
		}

		// Un file XML leggibile, senza comandi codificati. solo: niente add-on di CurseForge.
		public static string TaskXml(string script, bool solo)
		{
			string user = SecurityElement.Escape(Environment.UserDomainName + "\\" + Environment.UserName);
			string args = "--headless powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File " + ScriptArgs(script, solo);
			return
				"<?xml version=\"1.0\" encoding=\"UTF-16\"?>\r\n" +
				"<Task version=\"1.2\" xmlns=\"http://schemas.microsoft.com/windows/2004/02/mit/task\">\r\n" +
				"  <RegistrationInfo><Description>Aggiorna All For One: Retail e gli altri add-on di WoW Retail</Description></RegistrationInfo>\r\n" +
				"  <Triggers>\r\n" +
				"    <LogonTrigger><Enabled>true</Enabled><UserId>" + user + "</UserId></LogonTrigger>\r\n" +
				"    <CalendarTrigger><StartBoundary>2026-01-01T17:30:00</StartBoundary><Enabled>true</Enabled><ScheduleByDay><DaysInterval>1</DaysInterval></ScheduleByDay></CalendarTrigger>\r\n" +
				"  </Triggers>\r\n" +
				"  <Principals><Principal id=\"Author\"><UserId>" + user + "</UserId><LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel></Principal></Principals>\r\n" +
				"  <Settings><StartWhenAvailable>true</StartWhenAvailable><DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries><StopIfGoingOnBatteries>false</StopIfGoingOnBatteries><ExecutionTimeLimit>PT1H</ExecutionTimeLimit><MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy></Settings>\r\n" +
				"  <Actions Context=\"Author\"><Exec><Command>conhost.exe</Command><Arguments>" + SecurityElement.Escape(args) + "</Arguments></Exec></Actions>\r\n" +
				"</Task>\r\n";
		}

		bool Schedule(string updater, string script, bool solo)
		{
			string file = Path.Combine(updater, "operazione.xml");
			File.WriteAllText(file, TaskXml(script, solo), Encoding.Unicode);
			int code = RunProgram("schtasks.exe", "/Create /TN \"" + TaskName + "\" /XML \"" + file + "\" /F", null);
			try { File.Delete(file); } catch { }
			return code == 0;
		}

		static int RunProgram(string exe, string args, Action<string> output)
		{
			var psi = new ProcessStartInfo(exe, args) { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true };
			if (output != null) psi.StandardOutputEncoding = Encoding.UTF8;
			using (var p = Process.Start(psi))
			{
				p.OutputDataReceived += delegate(object s, DataReceivedEventArgs e)
				{
					if (output != null && !string.IsNullOrEmpty(e.Data)) output("  " + Regex.Replace(e.Data, @"^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\s+", ""));
				};
				p.ErrorDataReceived += delegate { };
				p.BeginOutputReadLine();
				p.BeginErrorReadLine();
				p.WaitForExit();
				return p.ExitCode;
			}
		}
	}
}
