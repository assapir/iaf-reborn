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
en.DataInside=Data is inside the game's folder: move it out, pick it in the game's setup, run again.
he.DataInside=הנתונים בתוך תיקיית המשחק: יש להעביר החוצה, לבחור בהתקנת המשחק, ולהפעיל שוב.
he.AdditionalIcons=קיצורי דרך נוספים:
he.CreateDesktopIcon=קיצור דרך על &שולחן העבודה
he.LaunchProgram=הפעלת %1
en.ReadMe=Open the read-me file (README.txt)
he.ReadMe=פתיחת קובץ ההסבר (README.txt)

[Code]
function CreateFileW(Name: String; Access, Share: DWORD; Security: THandle; Disposition, Flags: DWORD;
  Template: THandle): THandle;
  external 'CreateFileW@kernel32.dll stdcall';
function GetFinalPathNameByHandleW(Handle: THandle; Path: String; Size, Flags: DWORD): DWORD;
  external 'GetFinalPathNameByHandleW@kernel32.dll stdcall';
function CloseHandle(Handle: THandle): BOOL;
  external 'CloseHandle@kernel32.dll stdcall';

// The folder `Path` with its junctions and links resolved; '' when Windows cannot say.
function FinalPath(const Path: String): String;
var
  Handle: THandle;
  Buffer: String;
  Length: DWORD;
begin
  Result := '';
  // No access asked, shared with everyone, an existing folder (FILE_FLAG_BACKUP_SEMANTICS), links followed.
  Handle := CreateFileW(Path, 0, 7, 0, 3, $02000000, 0);
  SetLength(Buffer, 32767);
  Length := GetFinalPathNameByHandleW(Handle, Buffer, 32767, 0);
  if (Length > 0) and (Length < 32767) then
    Result := Copy(Buffer, 1, Length);
  CloseHandle(Handle);
end;

function Under(const Path, Folder: String): Boolean;
begin
  Result := Pos(Lowercase(AddBackslash(Folder)), Lowercase(AddBackslash(Path))) = 1;
end;

// True when the saved data folder (Settings.set_data_folder) is there and is the game's folder or inside it, as
// written or through junctions: a new install and the uninstaller delete folders there. A folder that cannot be
// resolved counts as inside, so that nothing is deleted.
function DataInsideApp: Boolean;
var
  Lines: TArrayOfString;
  Data, App, FinalData, FinalApp: String;
begin
  Result := False;
  if not LoadStringsFromFile(ExpandConstant('{localappdata}\IAF\data-folder.txt'), Lines) then
    exit;
  if GetArrayLength(Lines) = 0 then
    exit;
  Data := Trim(Lines[0]);
  if Data = '' then
    exit;
  StringChangeEx(Data, '/', '\', True);
  Data := ExpandFileName(Data);
  App := ExpandConstant('{app}');
  if not (DirExists(Data) and DirExists(App)) then
    exit;
  FinalData := FinalPath(Data);
  FinalApp := FinalPath(App);
  Result := Under(Data, App) or (FinalData = '') or (FinalApp = '') or Under(FinalData, FinalApp);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if DataInsideApp then
    Result := CustomMessage('DataInside');
end;

function InitializeUninstall: Boolean;
begin
  Result := not DataInsideApp;
  if not Result then
    SuppressibleMsgBox(CustomMessage('DataInside'), mbError, MB_OK, IDOK);
end;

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
