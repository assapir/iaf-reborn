; One game's Windows installer (docs/release.md §1), built by tools/release/installer.sh with Inno Setup from the
; game's unpacked Windows bundle:
;   ISCC /DProject=<modern-iaf|iaf-reborn> /DName=<the game's folder and program name> /DVersion=<the nightly's>
;        /DBase=<versions.txt's number> /DSource=<the bundle's folder> /DOut=<out dir> installer.iss
; Per user (%LOCALAPPDATA%\Programs\<Name>), no admin prompt. The folder keeps the game's name: the update on start
; (docs/release.md §7) replaces that whole folder with the newer zip's <Name> folder, so the uninstaller lives outside it.

#if Project == "modern-iaf"
  #define Guid "{{E1F285DD-460C-4F1B-8AFB-E717A67ABA3C}"
#else
  #define Guid "{{2B02DAA2-3811-4097-80E1-E986BB1A7B23}"
#endif
#define Icon Project + "\branding\icon.ico"

[Setup]
AppId={#Guid}
AppName={#Name}
AppVersion={#Version}
AppVerName={#Name} {#Version}
AppPublisherURL=https://github.com/assapir/iaf-reborn
VersionInfoVersion={#Base}
DefaultDirName={autopf}\{#Name}
DisableDirPage=yes
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
UninstallFilesDir={localappdata}\IAF\uninstall\{#Project}
UninstallDisplayName={#Name}
UninstallDisplayIcon={app}\{#Icon}
SetupIconFile={#Source}\{#Icon}
OutputDir={#Out}
OutputBaseFilename={#Project}-nightly-windows-x86_64-setup
Compression=lzma2/max
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
WizardStyle=modern
ShowLanguageDialog=auto

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "he"; MessagesFile: "compiler:Languages\Hebrew.isl"

[Messages]
en.ConfirmUninstall=Remove %1? Its data folder, settings and pilot log stay.
he.ConfirmUninstall=להסיר את %1? תיקיית הנתונים, ההגדרות ויומן הטיסות נשמרים.
; Inno Setup's Hebrew addresses the reader in the masculine: the texts of this installer's pages and dialogs,
; written gender-neutral (CLAUDE.md "Every screen has Hebrew and English").
he.SetupLdrStartupMessage=תוכנה זו מתקינה את %1. להמשיך?
he.SetupAppRunningError=%1 פועל כעת.%n%nיש לסגור את כל חלונותיו ואז ללחוץ על 'אישור', או על 'ביטול' ליציאה.
he.UninstallAppRunningError=%1 פועל כעת.%n%nיש לסגור את כל חלונותיו ואז ללחוץ על 'אישור', או על 'ביטול' ליציאה.
he.ExitSetupMessage=ההתקנה לא הסתיימה. יציאה עכשיו תשאיר את התוכנה לא מותקנת.%n%nאפשר להפעיל את ההתקנה שוב בפעם אחרת.%n%nלצאת מההתקנה?
he.ButtonInstall=&התקנה
he.ButtonFinish=&סיום
he.SelectLanguageTitle=שפת ההתקנה
he.SelectLanguageLabel=באיזו שפה תוצג ההתקנה?
he.WelcomeLabel1=התקנת [name]
he.WelcomeLabel2=אשף זה מתקין את [name/ver] במחשב.%n%nמומלץ לסגור את היישומים הפתוחים לפני ההתקנה.
he.ClickNext=להמשך: 'הבא'. ליציאה: 'ביטול'.
he.WizardSelectTasks=משימות נוספות
he.SelectTasksDesc=אילו משימות נוספות לבצע?
he.SelectTasksLabel2=יש לבחור את המשימות הנוספות בהתקנת [name]. להמשך: 'הבא'.
he.WizardReady=הכול מוכן להתקנה
he.ReadyLabel1=הכול מוכן להתקנת [name] במחשב.
he.ReadyLabel2a=להתקנה: 'התקנה'. לשינוי הבחירות: 'הקודם'.
he.ReadyLabel2b=להתקנה: 'התקנה'.
he.ApplicationsFound=היישומים הבאים משתמשים בקבצים שההתקנה צריכה לעדכן. מומלץ לאפשר להתקנה לסגור אותם.
he.ApplicationsFound2=היישומים הבאים משתמשים בקבצים שההתקנה צריכה לעדכן. מומלץ לאפשר להתקנה לסגור אותם. בסוף ההתקנה הם יופעלו שוב.
he.CloseApplications=&סגירת היישומים
he.DontCloseApplications=&בלי לסגור את היישומים
he.ErrorCloseApplications=ההתקנה לא הצליחה לסגור את היישומים. מומלץ לסגור את היישומים שמשתמשים בקבצים שההתקנה מעדכנת, ואז להמשיך.
he.CannotContinue=ההתקנה לא יכולה להמשיך. ליציאה: 'ביטול'.
he.WizardInstalling=התקנה
he.InstallingLabel=[name] מותקן במחשב. נא להמתין...
he.FinishedHeadingLabel=סוף התקנת [name]
he.FinishedLabelNoIcons=[name] הותקן במחשב.
he.FinishedLabel=[name] הותקן במחשב. אפשר להפעיל אותו מקיצורי הדרך שנוספו.
he.ClickFinish=ליציאה: 'סיום'.
he.SetupAborted=ההתקנה לא הושלמה.%n%nיש לתקן את הבעיה ולהפעיל את ההתקנה שוב.
he.StatusClosingApplications=סגירת יישומים...
he.StatusCreateDirs=יצירת תיקיות...
he.StatusExtractFiles=העתקת קבצים...
he.StatusCreateIcons=יצירת קיצורי דרך...
he.StatusCreateRegistryEntries=רישום ההתקנה...
he.StatusSavingUninstall=שמירת המידע להסרה...
he.StatusRunProgram=סיום ההתקנה...
he.StatusRestartingApplications=הפעלת היישומים מחדש...
he.StatusRollback=ביטול השינויים...
he.UninstallStatusLabel=%1 מוסר מהמחשב. נא להמתין...
he.StatusUninstalling=הסרת %1...
he.UninstalledAll=%1 הוסר מהמחשב.
he.UninstalledMost=הסרת %1 הסתיימה.%n%nכמה פריטים לא הוסרו, ואפשר להסיר אותם ידנית.

[CustomMessages]
he.AdditionalIcons=קיצורי דרך נוספים:
he.CreateDesktopIcon=קיצור דרך על &שולחן העבודה
he.LaunchProgram=הפעלת %1
en.ReadMe=Open the read-me file (README.txt)
he.ReadMe=פתיחת קובץ ההסבר (README.txt)

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#Source}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

; The bundle's own folders, whole: an update on start or a newer install may leave files the install did not list.
; Only these: the data folder may be one the player chose inside the game's folder.
[InstallDelete]
Type: filesandordirs; Name: "{app}\{#Project}"
Type: filesandordirs; Name: "{app}\shared"
Type: filesandordirs; Name: "{app}\modern-iaf\data"
Type: filesandordirs; Name: "{app}\docs"
Type: filesandordirs; Name: "{app}\tools"
Type: filesandordirs; Name: "{app}\licenses"

[UninstallDelete]
Type: filesandordirs; Name: "{app}\{#Project}"
Type: filesandordirs; Name: "{app}\shared"
Type: filesandordirs; Name: "{app}\modern-iaf\data"
Type: filesandordirs; Name: "{app}\docs"
Type: filesandordirs; Name: "{app}\tools"
Type: filesandordirs; Name: "{app}\licenses"
Type: dirifempty; Name: "{app}\modern-iaf"
Type: dirifempty; Name: "{app}"

[Icons]
Name: "{autoprograms}\{#Name}"; Filename: "{app}\{#Name}.exe"; IconFilename: "{app}\{#Icon}"
Name: "{autodesktop}\{#Name}"; Filename: "{app}\{#Name}.exe"; IconFilename: "{app}\{#Icon}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#Name}.exe"; Description: "{cm:LaunchProgram,{#Name}}"; Flags: nowait postinstall skipifsilent
; The bundle's README.txt (tools/release/readme/): offered on the last page, unticked.
Filename: "{app}\README.txt"; Description: "{cm:ReadMe}"; Flags: nowait postinstall shellexec skipifsilent unchecked
