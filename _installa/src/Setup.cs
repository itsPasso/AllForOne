// All For One! - installazione guidata per WoW Forever.
// Compilato con il csc di .NET Framework 4 (C# 5): niente sintassi recente.
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Security;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Forms;
using Microsoft.Win32;

namespace AllForOneSetup
{
	static class Program
	{
		[STAThread]
		static void Main()
		{
			ServicePointManager.SecurityProtocol = (SecurityProtocolType)3072; // TLS 1.2
			Application.EnableVisualStyles();
			Application.SetCompatibleTextRenderingDefault(false);
			string[] args = Environment.GetCommandLineArgs();
			// Solo per lo sviluppo: salva ogni passo come immagine.
			if (args.Length > 2 && args[1] == "--anteprima")
			{
				var w = new Wizard();
				w.Snapshots(args[2]);
				return;
			}
			// Solo per lo sviluppo: prova lo scaricamento in una cartella finta.
			if (args.Length > 2 && args[1] == "--prova-scarica")
			{
				var w = new Wizard();
				try { w.DownloadRelease(Path.Combine(args[2], @"Interface\AddOns")); File.WriteAllText(Path.Combine(args[2], "esito.txt"), "ok"); }
				catch (Exception ex) { File.WriteAllText(Path.Combine(args[2], "esito.txt"), "errore: " + ex.ToString()); }
				return;
			}
			Application.Run(new Wizard());
		}
	}

	static class Colors
	{
		public static readonly Color Bg = Color.FromArgb(22, 20, 31);
		public static readonly Color Panel = Color.FromArgb(33, 30, 46);
		public static readonly Color Edge = Color.FromArgb(58, 52, 80);
		public static readonly Color Accent = Color.FromArgb(174, 122, 255);
		public static readonly Color Text = Color.FromArgb(238, 234, 246);
		public static readonly Color Muted = Color.FromArgb(170, 163, 190);
		public static readonly Color Ok = Color.FromArgb(120, 214, 140);
		public static readonly Color Bad = Color.FromArgb(240, 110, 110);
	}

	class Wizard : Form
	{
		const string Repo = "itsPasso/AllForOne";
		const string TaskName = "All For One - aggiorna add-on";

		readonly string[] titles = {
			"Benvenuto", "Cartella di WoW Forever", "Chiave di CurseForge",
			"Aggiornamenti", "Installazione", "Fatto"
		};

		int step;
		readonly Panel[] pages = new Panel[6];
		Label lblStep, lblTitle;
		Button btnBack, btnNext;

		// Passo 2
		TextBox txtFolder;
		Label lblFolderState;
		string foreverDir;

		// Passo 3
		TextBox txtKey;
		Label lblKeyState;
		bool keyOk;

		// Passo 4
		CheckBox chkAuto, chkNow;

		// Passo 5
		TextBox txtLog;
		ProgressBar bar;
		bool installed;

		public Wizard()
		{
			Text = "All For One! - installazione";
			ClientSize = new Size(640, 460);
			FormBorderStyle = FormBorderStyle.FixedSingle;
			MaximizeBox = false;
			StartPosition = FormStartPosition.CenterScreen;
			BackColor = Colors.Bg;
			ForeColor = Colors.Text;
			Font = new Font("Segoe UI", 10f);
			try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

			// Testata
			var head = new Panel { Dock = DockStyle.Top, Height = 78, BackColor = Colors.Panel };
			Controls.Add(head);
			var logo = new PictureBox { Location = new Point(20, 15), Size = new Size(48, 48), SizeMode = PictureBoxSizeMode.Zoom };
			try { logo.Image = Icon.ExtractAssociatedIcon(Application.ExecutablePath).ToBitmap(); } catch { }
			head.Controls.Add(logo);
			lblStep = new Label { Location = new Point(80, 14), AutoSize = true, ForeColor = Colors.Accent, Font = new Font("Segoe UI", 9f, FontStyle.Bold) };
			head.Controls.Add(lblStep);
			lblTitle = new Label { Location = new Point(78, 32), AutoSize = true, ForeColor = Colors.Text, Font = new Font("Segoe UI Semibold", 16f) };
			head.Controls.Add(lblTitle);
			var line = new Panel { Dock = DockStyle.Bottom, Height = 2, BackColor = Colors.Accent };
			head.Controls.Add(line);

			// Piede
			var foot = new Panel { Dock = DockStyle.Bottom, Height = 60, BackColor = Colors.Panel };
			Controls.Add(foot);
			btnNext = MakeButton("Avanti", true);
			btnNext.Location = new Point(510, 14);
			btnNext.Click += delegate { GoNext(); };
			foot.Controls.Add(btnNext);
			btnBack = MakeButton("Indietro", false);
			btnBack.Location = new Point(390, 14);
			btnBack.Click += delegate { if (step > 0) Show(step - 1); };
			foot.Controls.Add(btnBack);

			for (int i = 0; i < pages.Length; i++)
			{
				pages[i] = new Panel { Location = new Point(0, 78), Size = new Size(640, 322), BackColor = Colors.Bg, Visible = false };
				Controls.Add(pages[i]);
			}
			BuildWelcome(pages[0]);
			BuildFolder(pages[1]);
			BuildKey(pages[2]);
			BuildOptions(pages[3]);
			BuildInstall(pages[4]);
			BuildDone(pages[5]);
			Show(0);
			DetectExisting();
		}

		// ---------------------------------------------------------------- UI

		static Button MakeButton(string text, bool primary)
		{
			var b = new Button
			{
				Text = text, Size = new Size(110, 34), FlatStyle = FlatStyle.Flat, Cursor = Cursors.Hand,
				BackColor = primary ? Colors.Accent : Colors.Panel,
				ForeColor = primary ? Color.FromArgb(20, 16, 30) : Colors.Text,
				Font = new Font("Segoe UI Semibold", 10f)
			};
			b.FlatAppearance.BorderColor = primary ? Colors.Accent : Colors.Edge;
			b.FlatAppearance.BorderSize = 1;
			// Con FlatStyle.Flat Windows non ingrigisce il pulsante spento: lo facciamo noi.
			b.EnabledChanged += delegate
			{
				b.BackColor = !b.Enabled ? Colors.Panel : (primary ? Colors.Accent : Colors.Panel);
				b.ForeColor = !b.Enabled ? Colors.Muted : (primary ? Color.FromArgb(20, 16, 30) : Colors.Text);
				b.FlatAppearance.BorderColor = !b.Enabled ? Colors.Edge : (primary ? Colors.Accent : Colors.Edge);
				b.Cursor = b.Enabled ? Cursors.Hand : Cursors.Default;
			};
			return b;
		}

		static Label Para(Control parent, string text, int y, int height)
		{
			var l = new Label { Text = text, Location = new Point(28, y), Size = new Size(584, height), ForeColor = Colors.Text };
			parent.Controls.Add(l);
			return l;
		}

		static Label Muted(Control parent, string text, int y, int height)
		{
			var l = Para(parent, text, y, height);
			l.ForeColor = Colors.Muted;
			l.Font = new Font("Segoe UI", 9f);
			return l;
		}

		static TextBox Field(Control parent, int y, int width)
		{
			var t = new TextBox
			{
				Location = new Point(28, y), Width = width, BackColor = Colors.Panel, ForeColor = Colors.Text,
				BorderStyle = BorderStyle.FixedSingle, Font = new Font("Segoe UI", 10.5f)
			};
			parent.Controls.Add(t);
			return t;
		}

		public void Snapshots(string dir)
		{
			Directory.CreateDirectory(dir);
			StartPosition = FormStartPosition.Manual;
			Location = new Point(-4000, -4000);
			ShowInTaskbar = false;
			Show();
			Application.DoEvents();
			for (int i = 0; i < pages.Length; i++)
			{
				if (i == 4) { txtLog.Text = "1/4  All For One\r\n     installato\r\n2/4  Aggiornatore\r\n     pronto"; }
				step = i;
				for (int p = 0; p < pages.Length; p++) pages[p].Visible = p == i;
				lblStep.Text = "PASSO " + (i + 1) + " DI " + pages.Length;
				lblTitle.Text = titles[i];
				btnBack.Visible = i > 0 && i < 4;
				btnNext.Text = i == 3 ? "Installa" : (i == 5 ? "Chiudi" : "Avanti");
				if (i == 1) AutoDetect();
				if (i == 5) lblDone.Text = "All For One! è installato.";
				Application.DoEvents();
				using (var bmp = new Bitmap(Width, Height))
				{
					DrawToBitmap(bmp, new Rectangle(0, 0, Width, Height));
					bmp.Save(Path.Combine(dir, "passo" + (i + 1) + ".png"));
				}
			}
		}

		void Show(int i)
		{
			step = i;
			for (int p = 0; p < pages.Length; p++) pages[p].Visible = p == i;
			lblStep.Text = "PASSO " + (i + 1) + " DI " + pages.Length;
			lblTitle.Text = titles[i];
			btnBack.Visible = i > 0 && i < 4;
			btnNext.Text = i == 3 ? "Installa" : (i == 5 ? "Chiudi" : "Avanti");
			btnNext.Enabled = i != 4;
			if (i == 1 && string.IsNullOrEmpty(foreverDir)) AutoDetect();
			if (i == 2 && string.IsNullOrEmpty(txtKey.Text)) LoadExistingKey();
			if (i == 4 && !installed) StartInstall();
		}

		void GoNext()
		{
			if (step == 1 && !CheckFolder(txtFolder.Text, true)) return;
			if (step == 2 && !keyOk)
			{
				if (!VerifyKey()) return;
			}
			if (step == 5) { Close(); return; }
			if (step == 4 && !installed)
			{
				txtLog.Clear();
				bar.Style = ProgressBarStyle.Marquee;
				StartInstall();
				return;
			}
			Show(step + 1);
		}

		// ------------------------------------------------------------ Passi

		void BuildWelcome(Panel p)
		{
			Para(p, "Questo programma installa All For One!, l'interfaccia completa per World of Warcraft Forever, e lo tiene aggiornato da solo.", 24, 48);
			Para(p, "In pochi passi:", 86, 22);
			Para(p, "1.  trova la cartella di WoW Forever\n2.  collega la tua chiave gratuita di CurseForge\n3.  scarica gli add-on che servono (Questie, SkillUp, GatherLite, BugSack...)\n4.  imposta l'aggiornamento automatico di tutto, All For One compreso", 112, 96);
			welcomeNote = Muted(p, "Non servono permessi di amministratore. Puoi rilanciarlo quando vuoi per cambiare la chiave o rifare l'aggiornamento automatico.\nChiudi WoW prima di continuare.", 224, 60);
			lblFound = Para(p, "", 210, 46);
			lblFound.ForeColor = Colors.Ok;
			lblFound.Visible = false;
			btnUpdate = MakeButton("Solo aggiorna", true);
			btnUpdate.Size = new Size(150, 34);
			btnUpdate.Location = new Point(28, 262);
			btnUpdate.Visible = false;
			btnUpdate.Click += delegate { QuickUpdate(); };
			p.Controls.Add(btnUpdate);
		}

		// Già installato (chiave salvata e add-on presenti): si salta tutto e si
		// aggiorna subito, tenendo chiave e impostazioni.
		Label welcomeNote, lblFound;
		Button btnUpdate;
		string savedKeyFile;
		bool quick;

		void DetectExisting()
		{
			try
			{
				AutoDetect();
				if (foreverDir == null) return;
				string kf = Path.Combine(foreverDir, @"AFO-Updater\curseforge.key");
				string toc = Path.Combine(foreverDir, @"Interface\AddOns\AllForOne\AllForOne.toc");
				if (!File.Exists(kf) || !File.Exists(toc) || File.ReadAllText(kf).Trim().Length < 20) return;
				string ver = "";
				foreach (string l in File.ReadAllLines(toc))
					if (l.StartsWith("## Version:")) { ver = l.Substring(11).Trim(); break; }
				savedKeyFile = kf;
				lblFound.Text = "All For One " + ver + " è già installato. Con \"Solo aggiorna\" scarico l'ultima versione e aggiorno gli add-on, tenendo chiave e impostazioni. Chiudi WoW prima.";
				welcomeNote.Visible = false;
				lblFound.Visible = true;
				btnUpdate.Visible = true;
			}
			catch { }
		}

		void QuickUpdate()
		{
			quick = true;
			txtKey.Text = File.ReadAllText(savedKeyFile).Trim();
			keyOk = true;
			// L'aggiornamento automatico resta com'era.
			chkAuto.Checked = RunProgram("schtasks.exe", "/Query /TN \"" + TaskName + "\"") == 0;
			chkNow.Checked = true;
			Show(4);
		}

		void BuildFolder(Panel p)
		{
			Para(p, "Dove si trova WoW Forever? Serve la cartella _forever_ (dentro c'è Wow.exe).", 24, 26);
			txtFolder = Field(p, 62, 470);
			txtFolder.TextChanged += delegate { CheckFolder(txtFolder.Text, false); };
			var browse = MakeButton("Sfoglia...", false);
			browse.Location = new Point(506, 58);
			browse.Click += delegate
			{
				using (var d = new FolderBrowserDialog())
				{
					d.Description = "Scegli la cartella World of Warcraft oppure _forever_";
					if (d.ShowDialog(this) == DialogResult.OK) txtFolder.Text = d.SelectedPath;
				}
			};
			p.Controls.Add(browse);
			lblFolderState = new Label { Location = new Point(28, 100), Size = new Size(584, 48) };
			p.Controls.Add(lblFolderState);
			Muted(p, "Di solito è qualcosa come:\nC:\\Program Files (x86)\\World of Warcraft\\_forever_\nPuoi scegliere anche la cartella World of Warcraft: trovo io _forever_ dentro.", 160, 80);
		}

		void BuildKey(Panel p)
		{
			Para(p, "Gli add-on si scaricano da CurseForge, che chiede una chiave personale (gratis, ognuno usa la sua):", 20, 44);
			Para(p, "1.  premi \"Apri CurseForge\" e accedi o registrati\n2.  nel menu a sinistra apri \"API keys\" e copia la chiave\n3.  incollala qui sotto (Ctrl+V) e premi \"Verifica\"", 68, 70);
			var open = MakeButton("Apri CurseForge", false);
			open.Size = new Size(150, 34);
			open.Location = new Point(28, 142);
			open.Click += delegate { try { Process.Start("https://console.curseforge.com/"); } catch { } };
			p.Controls.Add(open);
			txtKey = Field(p, 190, 470);
			txtKey.UseSystemPasswordChar = true;
			txtKey.TextChanged += delegate { keyOk = false; lblKeyState.Text = ""; };
			var verify = MakeButton("Verifica", true);
			verify.Location = new Point(506, 186);
			verify.Click += delegate { VerifyKey(); };
			p.Controls.Add(verify);
			lblKeyState = new Label { Location = new Point(28, 226), Size = new Size(584, 36) };
			p.Controls.Add(lblKeyState);
			Muted(p, "La chiave resta solo su questo PC, nella cartella AFO-Updater. Non passarla ad altri.", 262, 40);
		}

		void BuildOptions(Panel p)
		{
			chkAuto = new CheckBox
			{
				Text = "Aggiorna tutto in automatico (all'accesso a Windows e ogni giorno alle 18)",
				Location = new Point(28, 28), Size = new Size(590, 28), Checked = true, ForeColor = Colors.Text
			};
			p.Controls.Add(chkAuto);
			Muted(p, "Controlla le nuove versioni per Forever di Questie, SkillUp Forever, GatherLite, Forever Dual Gathering, BugSack, Pawn e degli altri add-on, e di All For One stesso. Le novità valgono dal successivo avvio del gioco.", 58, 60);
			chkNow = new CheckBox
			{
				Text = "Scarica subito gli add-on",
				Location = new Point(28, 128), Size = new Size(590, 28), Checked = true, ForeColor = Colors.Text
			};
			p.Controls.Add(chkNow);
			Muted(p, "Premi \"Installa\" per cominciare.", 170, 30);
		}

		void BuildInstall(Panel p)
		{
			bar = new ProgressBar { Location = new Point(28, 18), Size = new Size(584, 14), Style = ProgressBarStyle.Marquee };
			p.Controls.Add(bar);
			txtLog = new TextBox
			{
				Location = new Point(28, 44), Size = new Size(584, 262), Multiline = true, ReadOnly = true,
				ScrollBars = ScrollBars.Vertical, BackColor = Colors.Panel, ForeColor = Colors.Text,
				BorderStyle = BorderStyle.FixedSingle, Font = new Font("Consolas", 9f)
			};
			p.Controls.Add(txtLog);
		}

		Label lblDone;
		void BuildDone(Panel p)
		{
			lblDone = Para(p, "", 20, 40);
			lblDone.Font = new Font("Segoe UI Semibold", 11f);
			Para(p, "1.  Apri WoW Forever.\n2.  Nella schermata dei personaggi apri \"AddOns\" e lascia attivi All For One e Questie.\n3.  In gioco:\n      /afo  per tutti i comandi\n      /afo opzioni  per le impostazioni\n      /afo versione a  oppure  /afo versione b  per cambiare stile (poi /reload)\n      /afo profilo importa  per usare la disposizione di un amico", 64, 170);
			var log = MakeButton("Apri il registro", false);
			log.Size = new Size(150, 34);
			log.Location = new Point(28, 250);
			log.Click += delegate
			{
				try { Process.Start(Path.Combine(foreverDir ?? "", "AFO-Updater")); } catch { }
			};
			p.Controls.Add(log);
		}

		// ------------------------------------------------------ Cartella WoW

		static string Normalize(string path)
		{
			if (string.IsNullOrEmpty(path)) return null;
			path = path.Trim().Trim('"').TrimEnd('\\', '/');
			try
			{
				if (!Directory.Exists(path)) return null;
				string name = Path.GetFileName(path);
				if (name.Equals("_forever_", StringComparison.OrdinalIgnoreCase)) return path;
				string sub = Path.Combine(path, "_forever_");
				if (Directory.Exists(sub)) return sub;
				// Scelta una cartella dentro _forever_ (es. Interface\AddOns).
				string dir = path;
				for (int i = 0; i < 7 && dir != null; i++)
				{
					if (Path.GetFileName(dir).Equals("_forever_", StringComparison.OrdinalIgnoreCase)) return dir;
					dir = Path.GetDirectoryName(dir);
				}
			}
			catch { }
			return null;
		}

		bool CheckFolder(string path, bool showError)
		{
			string f = Normalize(path);
			bool ok = f != null && File.Exists(Path.Combine(f, "Wow.exe"));
			if (ok)
			{
				foreverDir = f;
				lblFolderState.ForeColor = Colors.Ok;
				lblFolderState.Text = "Trovata: " + f;
			}
			else
			{
				lblFolderState.ForeColor = Colors.Bad;
				lblFolderState.Text = string.IsNullOrEmpty(path) ? "Scegli la cartella con \"Sfoglia...\"." :
					"Qui non trovo WoW Forever (manca _forever_\\Wow.exe).";
				if (showError) txtFolder.Focus();
			}
			return ok;
		}

		void AutoDetect()
		{
			var guesses = new List<string>();
			// Il programma dentro la cartella dell'add-on.
			guesses.Add(AppDomain.CurrentDomain.BaseDirectory);
			try
			{
				foreach (string k in new[] { @"SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft", @"SOFTWARE\Blizzard Entertainment\World of Warcraft" })
				{
					using (var r = Registry.LocalMachine.OpenSubKey(k))
					{
						var v = r == null ? null : r.GetValue("InstallPath") as string;
						if (!string.IsNullOrEmpty(v)) guesses.Add(Path.GetDirectoryName(v.TrimEnd('\\')));
					}
				}
			}
			catch { }
			string pf = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86);
			guesses.Add(Path.Combine(pf, "World of Warcraft"));
			foreach (var d in DriveInfo.GetDrives())
			{
				if (d.DriveType != DriveType.Fixed) continue;
				foreach (string rel in new[] { "World of Warcraft", @"Games\World of Warcraft", @"Giochi\World of Warcraft",
					@"Battle.net\World of Warcraft", @"Program Files (x86)\World of Warcraft", @"Program Files\World of Warcraft" })
					guesses.Add(Path.Combine(d.RootDirectory.FullName, rel));
			}
			foreach (string g in guesses)
			{
				string f = Normalize(g);
				if (f != null && File.Exists(Path.Combine(f, "Wow.exe"))) { txtFolder.Text = f; return; }
			}
			CheckFolder("", false);
		}

		// -------------------------------------------------------- Chiave CF

		void LoadExistingKey()
		{
			if (foreverDir == null) return;
			string kf = Path.Combine(foreverDir, @"AFO-Updater\curseforge.key");
			if (File.Exists(kf))
			{
				txtKey.Text = File.ReadAllText(kf).Trim();
				lblKeyState.ForeColor = Colors.Muted;
				lblKeyState.Text = "Ho trovato la chiave che usavi: premi Avanti per tenerla (la controllo io).";
			}
		}

		// Toglie spazi, a capo e caratteri invisibili che a volte arrivano col copia e incolla.
		static string CleanKey(string s)
		{
			var sb = new StringBuilder();
			foreach (char c in s ?? "")
				if (c > ' ' && c != '​' && c != '‌' && c != '‍' && c != '﻿' && c != ' ') sb.Append(c);
			return sb.ToString().Trim('"', '\'');
		}

		bool VerifyKey()
		{
			string key = CleanKey(txtKey.Text);
			if (key != txtKey.Text) txtKey.Text = key;
			if (key.Length < 20)
			{
				lblKeyState.ForeColor = Colors.Bad;
				lblKeyState.Text = "Incolla la chiave di CurseForge.";
				return false;
			}
			Cursor = Cursors.WaitCursor;
			string why = null;
			try
			{
				var req = (HttpWebRequest)WebRequest.Create("https://api.curseforge.com/v1/games/1");
				req.Headers["x-api-key"] = key;
				req.Accept = "application/json";
				req.UserAgent = "AFO-Setup";
				req.Timeout = 20000;
				using (var resp = (HttpWebResponse)req.GetResponse()) { keyOk = resp.StatusCode == HttpStatusCode.OK; }
			}
			catch (WebException ex)
			{
				keyOk = false;
				var r = ex.Response as HttpWebResponse;
				if (r != null)
				{
					int code = (int)r.StatusCode;
					why = (code == 401 || code == 403)
						? "CurseForge rifiuta questa chiave (errore " + code + "). Copiala di nuovo intera da \"API keys\": inizia con $2a$10$ ed è lunga 60 caratteri (questa: " + key.Length + ")."
						: "CurseForge risponde con un errore (" + code + "). Riprova tra qualche minuto.";
				}
				else
				{
					why = "Non riesco a collegarmi a CurseForge: controlla la connessione, o se antivirus o firewall bloccano questo programma. (" + ex.Status + ")";
				}
			}
			catch (Exception ex) { keyOk = false; why = "Errore durante la verifica: " + ex.Message; }
			finally { Cursor = Cursors.Default; }
			lblKeyState.ForeColor = keyOk ? Colors.Ok : Colors.Bad;
			lblKeyState.Text = keyOk ? "La chiave funziona." : why;
			return keyOk;
		}

		// ------------------------------------------------------ Installazione

		void Log(string s)
		{
			if (InvokeRequired) { BeginInvoke(new Action<string>(Log), s); return; }
			txtLog.AppendText(s + "\r\n");
		}

		void StartInstall()
		{
			btnNext.Enabled = false;
			string key = CleanKey(txtKey.Text);
			bool auto = chkAuto.Checked, now = chkNow.Checked;
			var w = new BackgroundWorker();
			string error = null;
			w.DoWork += delegate
			{
				try { Install(key, auto, now); }
				catch (Exception ex) { error = ex.Message; }
			};
			w.RunWorkerCompleted += delegate
			{
				bar.Style = ProgressBarStyle.Continuous;
				bar.Value = 100;
				installed = error == null;
				if (error != null)
				{
					Log("");
					Log("ERRORE: " + error);
					btnBack.Visible = true;
					btnNext.Text = "Riprova";
					btnNext.Enabled = true;
					installed = false;
					return;
				}
				lblDone.Text = quick ? "All For One! è aggiornato." : "All For One! è installato.";
				btnNext.Enabled = true;
				btnNext.Text = "Avanti";
			};
			w.RunWorkerAsync();
		}

		void Install(string key, bool auto, bool now)
		{
			string addons = Path.Combine(foreverDir, @"Interface\AddOns");
			string afo = Path.Combine(addons, "AllForOne");
			string upd = Path.Combine(foreverDir, "AFO-Updater");
			Directory.CreateDirectory(addons);
			Directory.CreateDirectory(upd);

			// 1. All For One
			Log("1/4  All For One");
			// Sempre l'ultima versione: l'aggiornatore si copia da qui, e una copia
			// vecchia porterebbe con sé un aggiornatore vecchio.
			if (Directory.Exists(Path.Combine(afo, ".git")) && File.Exists(Path.Combine(afo, @"_installa\update.ps1")))
			{
				Log("     copia di sviluppo in " + afo + ", la lascio com'è");
			}
			else
			{
				Log("     scarico l'ultima versione da GitHub...");
				DownloadRelease(addons);
				Log("     installato in " + afo);
			}

			// 2. Aggiornatore e chiave
			Log("2/4  Aggiornatore");
			string updScript = Path.Combine(upd, "update.ps1");
			File.Copy(Path.Combine(afo, @"_installa\update.ps1"), updScript, true);
			File.WriteAllText(Path.Combine(upd, "curseforge.key"), key, new UTF8Encoding(false));
			Log("     pronto in " + upd);

			// 3. Operazione pianificata
			Log("3/4  Aggiornamento automatico");
			if (auto)
			{
				// Registrata con schtasks e un file XML leggibile, senza comandi codificati.
				string user = Environment.UserDomainName + "\\" + Environment.UserName;
				string args = "--headless powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File \"" + updScript + "\"";
				string xml =
					"<?xml version=\"1.0\" encoding=\"UTF-16\"?>\r\n" +
					"<Task version=\"1.2\" xmlns=\"http://schemas.microsoft.com/windows/2004/02/mit/task\">\r\n" +
					"  <RegistrationInfo><Description>Aggiorna gli add-on di WoW Forever usati da All For One</Description></RegistrationInfo>\r\n" +
					"  <Triggers>\r\n" +
					"    <LogonTrigger><Enabled>true</Enabled><UserId>" + SecurityElement.Escape(user) + "</UserId></LogonTrigger>\r\n" +
					"    <CalendarTrigger><StartBoundary>2026-01-01T18:00:00</StartBoundary><Enabled>true</Enabled><ScheduleByDay><DaysInterval>1</DaysInterval></ScheduleByDay></CalendarTrigger>\r\n" +
					"  </Triggers>\r\n" +
					"  <Principals><Principal id=\"Author\"><UserId>" + SecurityElement.Escape(user) + "</UserId><LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel></Principal></Principals>\r\n" +
					"  <Settings><StartWhenAvailable>true</StartWhenAvailable><DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries><StopIfGoingOnBatteries>false</StopIfGoingOnBatteries><ExecutionTimeLimit>PT1H</ExecutionTimeLimit><MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy></Settings>\r\n" +
					"  <Actions Context=\"Author\"><Exec><Command>conhost.exe</Command><Arguments>" + SecurityElement.Escape(args) + "</Arguments></Exec></Actions>\r\n" +
					"</Task>\r\n";
				string xmlFile = Path.Combine(upd, "operazione.xml");
				File.WriteAllText(xmlFile, xml, Encoding.Unicode);
				int code = RunProgram("schtasks.exe", "/Create /TN \"" + TaskName + "\" /XML \"" + xmlFile + "\" /F");
				try { File.Delete(xmlFile); } catch { }
				Log(code == 0 ? "     attivo: all'accesso a Windows e ogni giorno alle 18" : "     non riuscito (puoi aggiornare rilanciando questo programma)");
			}
			else
			{
				RunProgram("schtasks.exe", "/Delete /TN \"" + TaskName + "\" /F");
				Log("     spento");
			}

			// 4. Add-on
			Log("4/4  Add-on");
			if (now)
			{
				Log("     scarico e aggiorno (può richiedere un minuto)...");
				RunPowerShell("-NoProfile -ExecutionPolicy Bypass -File \"" + updScript + "\"", true);
			}
			else Log("     saltato");
			Log("");
			Log("Fatto.");
		}

		static int RunProgram(string exe, string args)
		{
			var psi = new ProcessStartInfo(exe, args)
			{
				UseShellExecute = false, CreateNoWindow = true,
				RedirectStandardOutput = true, RedirectStandardError = true
			};
			using (var p = Process.Start(psi))
			{
				p.StandardOutput.ReadToEnd();
				p.StandardError.ReadToEnd();
				p.WaitForExit();
				return p.ExitCode;
			}
		}

		int RunPowerShell(string args, bool showOutput)
		{
			var psi = new ProcessStartInfo("powershell.exe", args)
			{
				UseShellExecute = false, CreateNoWindow = true,
				RedirectStandardOutput = true, RedirectStandardError = true,
				StandardOutputEncoding = Encoding.UTF8
			};
			using (var p = Process.Start(psi))
			{
				if (showOutput)
				{
					p.OutputDataReceived += delegate(object s, DataReceivedEventArgs e)
					{
						if (!string.IsNullOrEmpty(e.Data)) Log("     " + Regex.Replace(e.Data, @"^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\s+", ""));
					};
					p.BeginOutputReadLine();
				}
				else p.StandardOutput.ReadToEnd();
				p.StandardError.ReadToEnd();
				p.WaitForExit();
				return p.ExitCode;
			}
		}

		public void DownloadRelease(string addons)
		{
			string json;
			using (var wc = new WebClient())
			{
				wc.Headers["User-Agent"] = "AllForOne-Setup";
				json = wc.DownloadString("https://api.github.com/repos/" + Repo + "/releases/latest");
			}
			var m = Regex.Match(json, "\"browser_download_url\"\\s*:\\s*\"([^\"]+\\.zip)\"");
			if (!m.Success) throw new Exception("non trovo lo zip dell'ultima versione su GitHub");
			// Cartella di lavoro accanto agli add-on, sullo stesso disco: Directory.Move
			// non sposta da un disco all'altro (TEMP sta su C:, il gioco magari su D:).
			string tmp = Path.Combine(addons, ".afo-setup-" + Guid.NewGuid().ToString("N"));
			Directory.CreateDirectory(tmp);
			try
			{
				string zip = Path.Combine(tmp, "afo.zip");
				using (var wc = new WebClient())
				{
					wc.Headers["User-Agent"] = "AllForOne-Setup";
					wc.DownloadFile(m.Groups[1].Value, zip);
				}
				string x = Path.Combine(tmp, "x");
				ZipFile.ExtractToDirectory(zip, x);
				string src = Path.Combine(x, "AllForOne");
				if (!File.Exists(Path.Combine(src, "AllForOne.toc"))) throw new Exception("lo zip scaricato non contiene AllForOne");
				string dst = Path.Combine(addons, "AllForOne");
				if (Directory.Exists(dst))
				{
					if (Directory.Exists(Path.Combine(dst, ".git"))) throw new Exception("la cartella AllForOne è una copia di sviluppo: non la sostituisco");
					string old = dst + ".old";
					if (Directory.Exists(old)) Directory.Delete(old, true);
					Directory.Move(dst, old);
				}
				try
				{
					Directory.Move(src, dst);
				}
				catch
				{
					if (Directory.Exists(dst + ".old") && !Directory.Exists(dst)) Directory.Move(dst + ".old", dst);
					throw;
				}
				try { if (Directory.Exists(dst + ".old")) Directory.Delete(dst + ".old", true); } catch { }
			}
			finally
			{
				try { Directory.Delete(tmp, true); } catch { }
			}
		}
	}
}
