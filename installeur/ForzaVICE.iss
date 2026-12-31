; Installeur autonome Windows de ForzaVICE (Inno Setup 6).
; - Propose le mod en jeu + l'app ForzaVICE Companion optionnelle (Rust natif, zero WebView).
; - Auto-detecte BOTH le dossier du lanceur (tequila.exe) ET la zone d'installation GTA VI.
; - Dependances VISE intelligentes : decochees automatiquement si deja presentes, cochees si manquantes.
; - Lance par outils/empaqueter.py (dependances propres MIT stagees dans _deps_vise\).
#ifndef Version
  #define Version "2.2.0"
#endif
#define Chez "{autopf}\ForzaVICE"

[Setup]
AppId={{7F4C2A1E-9B83-4D65-A2C1-4F0E5A9B1C00}
AppName=ForzaVICE
AppVersion={#Version}
AppVerName=ForzaVICE v{#Version}
AppPublisher=t12lve
DefaultDirName={code:DossierTrouve}
DirExistsWarning=no
DisableDirPage=no
DisableProgramGroupPage=yes
DisableWelcomePage=no
LicenseFile=..\LICENSE
SetupIconFile=images\ForzaVICE.ico
UninstallFilesDir={#Chez}
UninstallDisplayName=ForzaVICE
UninstallDisplayIcon={#Chez}\ForzaVICE.ico
OutputDir=..\dist
OutputBaseFilename=ForzaVICE-Setup-v{#Version}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern dark
WizardImageFile=images\cote.bmp,images\cote@2x.bmp
WizardSmallImageFile=images\petit.bmp,images\petit@2x.bmp
WizardImageBackColor=#121317
WizardSmallImageBackColor=#121317
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"

[CustomMessages]
en.CompMod=ForzaVICE v{#Version} (Forza HUD, 10 langs, 3D RT Horizon App, Lumina SFX)
fr.CompMod=ForzaVICE v{#Version} (HUD Forza, 10 langues, App 3D RT Horizon, Lumina SFX)
en.CompVise=VISE Runtime & Luau (1.0.1+ / 1.2.0) — auto-checked if missing
fr.CompVise=VISE Runtime & Luau (1.0.1+ / 1.2.0) — coché si manquant
en.CompOverlay=Enable VISE HUD Overlay (enable_overlay = true in vise.ini)
fr.CompOverlay=Activer l'overlay HUD VISE (enable_overlay = true dans vise.ini)
en.CompMnk=VISE Keyboard/Mouse (vise-mnk.asi — optional)
fr.CompMnk=VISE Clavier/Souris (vise-mnk.asi — optionnel)
en.CompVfs=VISE VFS (vise-vfs.asi — optional)
fr.CompVfs=VISE VFS (vise-vfs.asi — optionnel)
en.CompCompanion=ForzaVICE Companion (native Rust app for optional online Top 100 leaderboard)
fr.CompCompanion=ForzaVICE Companion (appli Rust native pour le Top 100 en ligne opt-in)

en.LauncherLbl=Launcher folder (tequila.exe):
fr.LauncherLbl=Dossier du lanceur (tequila.exe) :
en.GameDirLbl=GTA VI game installation folder (optional confirmation — holds data\ttdb):
fr.GameDirLbl=Zone d'installation GTA VI (confirmation — contient data\ttdb) :
en.BrowseGame=Browse...
fr.BrowseGame=Parcourir...
en.GameFound=Game zone detected:
fr.GameFound=Zone du jeu détectée :
en.GameMissing=Game zone not detected automatically. You may browse to select it (contains data\ttdb).
fr.GameMissing=Zone du jeu non détectée automatiquement. Vous pouvez la choisir (contient data\ttdb).
en.GameInvalid=Warning: data\ttdb not found in this game folder.
fr.GameInvalid=Attention : data\ttdb introuvable dans ce dossier de jeu.
en.FoundEngine=Launcher valid. Target engine(s):
fr.FoundEngine=Lanceur valide. Moteur(s) cible(s) :
en.FoundNoVise=Launcher found, VISE missing (will be pre-checked on the next page).
fr.FoundNoVise=Lanceur trouvé, VISE manquant (pré-coché à l'étape suivante).
en.NoLauncher=tequila.exe was not found in this folder.%n%nSelect your launcher folder (the one that holds tequila.exe).
fr.NoLauncher=tequila.exe est introuvable dans ce dossier.%n%nChoisissez le dossier de votre lanceur (celui qui contient tequila.exe).
en.NoLauncherShort=Select the folder holding tequila.exe.
fr.NoLauncherShort=Choisissez le dossier contenant tequila.exe.
en.NeedVise=VISE is not installed in this folder. Keep "VISE Runtime & Luau" checked on the next page or install VISE first.
fr.NeedVise=VISE n'est pas installé dans ce dossier. Laissez « VISE Runtime & Luau » coché ou installez VISE d'abord.
en.NotOurs=This folder is not ForzaVICE, so nothing was changed:%n%1
fr.NotOurs=Ce dossier n'est pas ForzaVICE, rien n'a été changé :%n%1
en.Running=The game is running. Close it, then try again.
fr.Running=Le jeu tourne. Fermez-le, puis recommencez.
en.DepsStatusTitle=Detected status for selected launcher:
fr.DepsStatusTitle=État détecté dans le lanceur sélectionné :
en.StPresent=already present (unchecked)
fr.StPresent=déjà présent (décoché)
en.StMissing=missing (checked)
fr.StMissing=manquant (coché)
en.StOptAbsent=not installed (optional)
fr.StOptAbsent=non installé (optionnel)
en.StOverlayOn=already enabled (unchecked)
fr.StOverlayOn=déjà activé (décoché)
en.StOverlayOff=disabled or missing (checked)
fr.StOverlayOff=désactivé ou absent (coché)
en.ReadReadme=Open README
fr.ReadReadme=Ouvrir le lisez-moi
en.LaunchCompanion=Launch ForzaVICE Companion (Horizon & Online Top 100)
fr.LaunchCompanion=Lancer ForzaVICE Companion (Horizon & Top 100 en ligne)
en.BrowseGameTitle=Select your GTA VI game installation folder (containing data\ttdb)
fr.BrowseGameTitle=Sélectionnez la zone d'installation de GTA VI (contenant data\ttdb)

[Components]
Name: "mod"; Description: "{cm:CompMod}"; Flags: fixed
Name: "dep_vise"; Description: "{cm:CompVise}"
Name: "dep_overlay"; Description: "{cm:CompOverlay}"
Name: "dep_mnk"; Description: "{cm:CompMnk}"
Name: "dep_vfs"; Description: "{cm:CompVfs}"
Name: "companion"; Description: "{cm:CompCompanion}"

[InstallDelete]
Type: filesandordirs; Name: "{app}\packages\forzavice"; Check: TargetClassic
Type: filesandordirs; Name: "{app}\native\packages\forzavice"; Check: TargetNative

[UninstallDelete]
; Never removes VISE, vise.ini, game-dir.txt, or other mods!
Type: filesandordirs; Name: "{app}\packages\forzavice"
Type: filesandordirs; Name: "{app}\native\packages\forzavice"

[Files]
; Clean MIT VISE Runtime & Luau (only if user keeps dep_vise checked!)
Source: "_deps_vise\xinput1_4.dll"; DestDir: "{app}"; Components: dep_vise; Check: DepTargetClassic; Flags: ignoreversion skipifsourcedoesntexist
Source: "_deps_vise\vise_core.dll"; DestDir: "{app}"; Components: dep_vise; Check: DepTargetClassic; Flags: ignoreversion skipifsourcedoesntexist
Source: "_deps_vise\ViceHook.dll"; DestDir: "{app}"; Components: dep_vise; Check: DepTargetClassic; Flags: ignoreversion skipifsourcedoesntexist
Source: "_deps_vise\ViceHook.ini"; DestDir: "{app}"; Components: dep_vise; Check: DepTargetClassic; Flags: onlyifdoesntexist uninsneveruninstall skipifsourcedoesntexist
Source: "_deps_vise\vise-bundle.json"; DestDir: "{app}"; Components: dep_vise; Check: DepTargetClassic; Flags: ignoreversion skipifsourcedoesntexist
Source: "_deps_vise\plugins\vise-luau.asi"; DestDir: "{app}\plugins"; Components: dep_vise; Check: DepTargetClassic; Flags: ignoreversion skipifsourcedoesntexist
Source: "_deps_vise\profiles\*"; DestDir: "{app}\profiles"; Components: dep_vise; Check: DepTargetClassic; Flags: ignoreversion recursesubdirs skipifsourcedoesntexist
Source: "_deps_vise\scripts\lib\*"; DestDir: "{app}\scripts\lib"; Components: dep_vise; Check: DepTargetClassic; Flags: ignoreversion recursesubdirs skipifsourcedoesntexist

Source: "_deps_vise\xinput1_4.dll"; DestDir: "{app}\native"; Components: dep_vise; Check: DepTargetNative; Flags: ignoreversion skipifsourcedoesntexist
Source: "_deps_vise\vise_core.dll"; DestDir: "{app}\native"; Components: dep_vise; Check: DepTargetNative; Flags: ignoreversion skipifsourcedoesntexist
Source: "_deps_vise\ViceHook.dll"; DestDir: "{app}\native"; Components: dep_vise; Check: DepTargetNative; Flags: ignoreversion skipifsourcedoesntexist
Source: "_deps_vise\ViceHook.ini"; DestDir: "{app}\native"; Components: dep_vise; Check: DepTargetNative; Flags: onlyifdoesntexist uninsneveruninstall skipifsourcedoesntexist
Source: "_deps_vise\vise-bundle.json"; DestDir: "{app}\native"; Components: dep_vise; Check: DepTargetNative; Flags: ignoreversion skipifsourcedoesntexist
Source: "_deps_vise\plugins\vise-luau.asi"; DestDir: "{app}\native\plugins"; Components: dep_vise; Check: DepTargetNative; Flags: ignoreversion skipifsourcedoesntexist
Source: "_deps_vise\profiles\*"; DestDir: "{app}\native\profiles"; Components: dep_vise; Check: DepTargetNative; Flags: ignoreversion recursesubdirs skipifsourcedoesntexist
Source: "_deps_vise\scripts\lib\*"; DestDir: "{app}\native\scripts\lib"; Components: dep_vise; Check: DepTargetNative; Flags: ignoreversion recursesubdirs skipifsourcedoesntexist

; Optional VISE Keyboard/Mouse plugin
Source: "_deps_vise\plugins\vise-mnk.asi"; DestDir: "{app}\plugins"; Components: dep_mnk; Check: TargetClassic; Flags: ignoreversion skipifsourcedoesntexist
Source: "_deps_vise\plugins\vise-mnk.asi"; DestDir: "{app}\native\plugins"; Components: dep_mnk; Check: TargetNative; Flags: ignoreversion skipifsourcedoesntexist

; Optional VISE VFS plugin
Source: "_deps_vise\plugins\vise-vfs.asi"; DestDir: "{app}\plugins"; Components: dep_vfs; Check: TargetClassic; Flags: ignoreversion skipifsourcedoesntexist
Source: "_deps_vise\plugins\vise-vfs.asi"; DestDir: "{app}\native\plugins"; Components: dep_vfs; Check: TargetNative; Flags: ignoreversion skipifsourcedoesntexist

; ForzaVICE mod package (Classic &/or Native engines)
Source: "..\mod\forzavice\*"; Excludes: "\tests,__pycache__,*.pyc,*.bak,skillsong.png"; DestDir: "{app}\packages\forzavice"; Components: mod; Check: TargetClassic; Flags: ignoreversion recursesubdirs
Source: "..\mod\forzavice\*"; Excludes: "\tests,__pycache__,*.pyc,*.bak,skillsong.png"; DestDir: "{app}\native\packages\forzavice"; Components: mod; Check: TargetNative; Flags: ignoreversion recursesubdirs

; Docs & Uninstall metadata stored cleanly in Program Files (never pollutes launcher dir)
Source: "images\ForzaVICE.ico"; DestDir: "{#Chez}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{#Chez}"; DestName: "LICENSE.txt"; Flags: ignoreversion
Source: "..\mod\forzavice\assets\sfx\LICENSE-Lumina-SFX.txt"; DestDir: "{#Chez}"; DestName: "LICENSE-Lumina-SFX.txt"; Flags: ignoreversion skipifsourcedoesntexist
Source: "..\paquet\LISEZMOI.txt"; DestDir: "{#Chez}"; Languages: fr; Flags: ignoreversion
Source: "..\paquet\README.txt"; DestDir: "{#Chez}"; Languages: en; Flags: ignoreversion
Source: "..\README.md"; DestDir: "{#Chez}"; Flags: ignoreversion
Source: "..\README.en.md"; DestDir: "{#Chez}"; Flags: ignoreversion
Source: "..\companion\target\release\ForzaVICE-Companion.exe"; DestDir: "{#Chez}"; Components: companion; Flags: ignoreversion skipifsourcedoesntexist

[Icons]
Name: "{userprograms}\ForzaVICE\ForzaVICE Companion"; Filename: "{#Chez}\ForzaVICE-Companion.exe"; IconFilename: "{#Chez}\ForzaVICE.ico"; Components: companion

[Run]
Filename: "{#Chez}\ForzaVICE-Companion.exe"; Description: "{cm:LaunchCompanion}"; Components: companion; Flags: postinstall shellexec nowait skipifsilent unchecked
Filename: "{#Chez}\LISEZMOI.txt"; Description: "{cm:ReadReadme}"; Languages: fr; Flags: postinstall shellexec nowait skipifsilent unchecked
Filename: "{#Chez}\README.txt"; Description: "{cm:ReadReadme}"; Languages: en; Flags: postinstall shellexec nowait skipifsilent unchecked

[Code]
var
  LauncherStatusLbl: TNewStaticText;
  GameLbl: TNewStaticText;
  GameDirEdit: TNewEdit;
  BtnBrowseGame: TNewButton;
  GameStatusLbl: TNewStaticText;
  DepsStatusLbl: TNewStaticText;
  Cherche: Boolean;
  Trouve: string;
  LastDepsDir: string;

function Lit(Fichier: string): string;
var
  Brut: AnsiString;
begin
  Result := '';
  if LoadStringFromFile(Fichier, Brut) then Result := UTF8Decode(Brut);
end;

function EstZoneJeu(Dossier: string): Boolean;
var
  D: string;
begin
  D := RemoveBackslashUnlessRoot(Trim(Dossier));
  Result := (D <> '') and (DirExists(AddBackslash(D) + 'data\ttdb') or FileExists(AddBackslash(D) + 'game_scarlett_master.exe'));
end;

function MoteurVise(Dossier: string): Boolean;
var
  D: string;
begin
  D := AddBackslash(Dossier);
  Result := FileExists(D + 'vise_core.dll') and FileExists(D + 'plugins\vise-luau.asi');
end;

function EstLanceurTequila(Dossier: string): Boolean;
begin
  Result := (Dossier <> '') and FileExists(AddBackslash(Dossier) + 'tequila.exe');
end;

function TargetClassic(): Boolean;
var
  D: string;
begin
  D := AddBackslash(WizardDirValue);
  Result := MoteurVise(D) or (WizardIsComponentSelected('dep_vise') and (not DirExists(D + 'native') or not MoteurVise(D + 'native')));
end;

function TargetNative(): Boolean;
var
  D: string;
begin
  D := AddBackslash(WizardDirValue);
  Result := MoteurVise(D + 'native') or (WizardIsComponentSelected('dep_vise') and DirExists(D + 'native'));
end;

function DepTargetClassic(): Boolean;
var
  D: string;
begin
  D := AddBackslash(WizardDirValue);
  Result := (not MoteurVise(D)) and (not MoteurVise(D + 'native'));
end;

function DepTargetNative(): Boolean;
var
  D: string;
begin
  D := AddBackslash(WizardDirValue);
  Result := DirExists(D + 'native') and (not MoteurVise(D + 'native'));
end;

function HexVal(C: Char): Integer;
begin
  if (C >= '0') and (C <= '9') then Result := Ord(C) - Ord('0')
  else if (C >= 'a') and (C <= 'f') then Result := Ord(C) - Ord('a') + 10
  else if (C >= 'A') and (C <= 'F') then Result := Ord(C) - Ord('A') + 10
  else Result := -1;
end;

procedure SauteBlancs(const S: string; var I: Integer);
begin
  while (I <= Length(S)) and ((S[I] = ' ') or (S[I] = #9) or (S[I] = #10) or (S[I] = #13)) do Inc(I);
end;

function LitChaineJson(const S: string; var I: Integer; var Val: string): Boolean;
var
  H0, H1, H2, H3: Integer;
begin
  Result := False;
  Val := '';
  if (I > Length(S)) or (S[I] <> '"') then Exit;
  Inc(I);
  while I <= Length(S) do
  begin
    if S[I] = '"' then
    begin
      Inc(I);
      Result := True;
      Exit;
    end;
    if (S[I] = '\') and (I < Length(S)) then
    begin
      if S[I + 1] = '\' then begin Val := Val + '\'; I := I + 2; end
      else if S[I + 1] = '"' then begin Val := Val + '"'; I := I + 2; end
      else if S[I + 1] = '/' then begin Val := Val + '/'; I := I + 2; end
      else if S[I + 1] = 'n' then begin Val := Val + #10; I := I + 2; end
      else if S[I + 1] = 'r' then begin Val := Val + #13; I := I + 2; end
      else if S[I + 1] = 't' then begin Val := Val + #9; I := I + 2; end
      else if (S[I + 1] = 'u') and (I + 5 <= Length(S)) then
      begin
        H0 := HexVal(S[I + 2]); H1 := HexVal(S[I + 3]);
        H2 := HexVal(S[I + 4]); H3 := HexVal(S[I + 5]);
        if (H0 >= 0) and (H1 >= 0) and (H2 >= 0) and (H3 >= 0) then
          Val := Val + Chr(H0 * 4096 + H1 * 256 + H2 * 16 + H3);
        I := I + 6;
      end
      else begin Val := Val + S[I + 1]; I := I + 2; end;
    end
    else
    begin
      Val := Val + S[I];
      Inc(I);
    end;
  end;
  Val := '';
end;

function SelonTequilaCle(Cle: string): string;
var
  S, Tok, Val, Secours: string;
  I, Prof: Integer;
  DansPaths: Boolean;
begin
  Result := '';
  Secours := '';
  S := Lit(ExpandConstant('{userappdata}\app.tequila.launcher\launcher-config.json'));
  I := 1;
  Prof := 0;
  DansPaths := False;
  while I <= Length(S) do
  begin
    SauteBlancs(S, I);
    if I > Length(S) then Break;
    if S[I] = '{' then begin Inc(Prof); Inc(I); end
    else if S[I] = '}' then
    begin
      if DansPaths and (Prof = 2) then DansPaths := False;
      if Prof > 0 then Dec(Prof);
      Inc(I);
    end
    else if S[I] = '"' then
    begin
      if not LitChaineJson(S, I, Tok) then Break;
      SauteBlancs(S, I);
      if (I <= Length(S)) and (S[I] = ':') then
      begin
        Inc(I);
        SauteBlancs(S, I);
        if (Prof = 1) and (Tok = 'paths') and (I <= Length(S)) and (S[I] = '{') then
        begin
          DansPaths := True;
          Inc(Prof);
          Inc(I);
        end
        else if (I <= Length(S)) and (S[I] = '"') then
        begin
          if not LitChaineJson(S, I, Val) then Break;
          if DansPaths and (Prof = 2) and (Tok = Cle) then begin Result := Val; Exit; end;
          if (Prof = 1) and (Tok = Cle) and (Secours = '') then Secours := Val;
        end;
      end;
    end
    else Inc(I);
  end;
  Result := Secours;
end;

function SelonTequila(): string;
var
  S: string;
begin
  S := SelonTequilaCle('larpExe');
  if S <> '' then Result := ExtractFileDir(S) else Result := '';
end;

function SelonWindows(Racine: Integer): string;
var
  Cles: TArrayOfString;
  I: Integer;
  Ou: string;
begin
  Result := '';
  if not RegGetSubkeyNames(Racine, 'Software\Microsoft\Windows\CurrentVersion\Uninstall', Cles) then Exit;
  for I := 0 to GetArrayLength(Cles) - 1 do
    if RegQueryStringValue(Racine, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\' + Cles[I], 'InstallLocation', Ou) and EstLanceurTequila(Ou) then
    begin
      Result := RemoveBackslashUnlessRoot(Ou);
      Exit;
    end;
end;

function Fouille(Base: string; Fond: Integer): string;
var
  R: TFindRec;
begin
  Result := '';
  if not FindFirst(Base + '*', R) then Exit;
  try
    repeat
      if ((R.Attributes and FILE_ATTRIBUTE_DIRECTORY) <> 0) and (R.Name <> '.') and (R.Name <> '..') and (Pos('$', R.Name) = 0) and (CompareText(R.Name, 'Windows') <> 0) then
      begin
        if EstLanceurTequila(Base + R.Name) then Result := Base + R.Name
        else if Fond > 1 then Result := Fouille(Base + R.Name + '\', Fond - 1);
      end;
    until (Result <> '') or not FindNext(R);
  finally
    FindClose(R);
  end;
end;

function DossierTrouve(Param: string): string;
var
  I: Integer;
begin
  if not Cherche then
  begin
    Cherche := True;
    Trouve := SelonTequila();
    if not EstLanceurTequila(Trouve) then Trouve := SelonWindows(HKCU);
    if Trouve = '' then Trouve := SelonWindows(HKLM);
    for I := Ord('C') to Ord('Z') do
      if Trouve = '' then Trouve := Fouille(Chr(I) + ':\', 2);
    if Trouve = '' then Trouve := 'C:\Tequila';
  end;
  Result := Trouve;
end;

function Racine(Choisi: string): string;
var
  Nom: string;
begin
  Result := RemoveBackslashUnlessRoot(Trim(Choisi));
  Nom := Lowercase(ExtractFileName(Result));
  if (Nom = 'packages') or (Nom = 'plugins') or (Nom = 'mods') or (Nom = 'scripts') then Result := ExtractFileDir(Result);
  if (CompareText(ExtractFileName(Result), 'native') = 0) and FileExists(AddBackslash(ExtractFileDir(Result)) + 'tequila.exe') then Result := ExtractFileDir(Result);
end;

function DetectGameDir(LauncherDir: string): string;
var
  L, G: string;
begin
  Result := '';
  L := AddBackslash(LauncherDir);
  if FileExists(L + 'game-dir.txt') then
  begin
    G := Trim(Lit(L + 'game-dir.txt'));
    if EstZoneJeu(G) then begin Result := RemoveBackslashUnlessRoot(G); Exit; end;
  end;
  if FileExists(L + 'native\game-dir.txt') then
  begin
    G := Trim(Lit(L + 'native\game-dir.txt'));
    if EstZoneJeu(G) then begin Result := RemoveBackslashUnlessRoot(G); Exit; end;
  end;
  G := Trim(SelonTequilaCle('gameDir'));
  if EstZoneJeu(G) then begin Result := RemoveBackslashUnlessRoot(G); Exit; end;
  if EstZoneJeu(LauncherDir) then Result := RemoveBackslashUnlessRoot(LauncherDir);
end;

function StripBom(S: string): string;
begin
  if (Length(S) >= 1) and (Ord(S[1]) = $FEFF) then Result := Copy(S, 2, Length(S) - 1)
  else Result := S;
end;

function TrimIniComment(S: string): string;
var
  P: Integer;
begin
  Result := S;
  P := Pos(';', Result);
  if P > 0 then Result := Copy(Result, 1, P - 1);
  P := Pos('#', Result);
  if P > 0 then Result := Copy(Result, 1, P - 1);
  Result := Lowercase(Trim(Result));
end;

function OverlayEnabledInFile(IniPath: string): Boolean;
var
  Lines: TArrayOfString;
  I, Eq: Integer;
  T, Sec, Key, Val: string;
  InVise: Boolean;
begin
  Result := False;
  if not LoadStringsFromFile(IniPath, Lines) then Exit;
  InVise := False;
  for I := 0 to GetArrayLength(Lines) - 1 do
  begin
    T := Trim(StripBom(Lines[I]));
    if (T = '') or (T[1] = ';') or (T[1] = '#') then Continue;
    if (T[1] = '[') and (T[Length(T)] = ']') then
    begin
      Sec := Lowercase(Trim(Copy(T, 2, Length(T) - 2)));
      InVise := (Sec = 'vise');
      Continue;
    end;
    if InVise then
    begin
      Eq := Pos('=', T);
      if Eq > 0 then
      begin
        Key := Lowercase(Trim(Copy(T, 1, Eq - 1)));
        if Key = 'enable_overlay' then
        begin
          Val := TrimIniComment(Copy(T, Eq + 1, Length(T) - Eq));
          Result := (Val = 'true') or (Val = '1') or (Val = 'yes');
          Exit;
        end;
      end;
    end;
  end;
end;

procedure PatchViseIni(IniPath: string);
var
  Lines: TArrayOfString;
  OutText, T, Sec, Key: string;
  I, Eq, ViseIdx, KeyIdx, N: Integer;
  InVise, Inserted: Boolean;
begin
  if not FileExists(IniPath) then
  begin
    OutText := '[vise]' + #13#10 +
               'enable_overlay = true' + #13#10 +
               'tick_hz = 60' + #13#10 +
               'game_tick = frame' + #13#10 +
               'log_level = info' + #13#10 +
               'enable_luau_watch = true' + #13#10 + #13#10 +
               '[luau]' + #13#10 +
               'max_scripts = 64' + #13#10;
    SaveStringToFile(IniPath, OutText, False);
    Exit;
  end;
  if not LoadStringsFromFile(IniPath, Lines) then Exit;
  N := GetArrayLength(Lines);
  InVise := False;
  ViseIdx := -1;
  KeyIdx := -1;
  for I := 0 to N - 1 do
  begin
    T := Trim(StripBom(Lines[I]));
    if (T = '') or (T[1] = ';') or (T[1] = '#') then Continue;
    if (T[1] = '[') and (T[Length(T)] = ']') then
    begin
      Sec := Lowercase(Trim(Copy(T, 2, Length(T) - 2)));
      InVise := (Sec = 'vise');
      if InVise and (ViseIdx = -1) then ViseIdx := I;
      Continue;
    end;
    if InVise then
    begin
      Eq := Pos('=', T);
      if Eq > 0 then
      begin
        Key := Lowercase(Trim(Copy(T, 1, Eq - 1)));
        if Key = 'enable_overlay' then
        begin
          KeyIdx := I;
          Break;
        end;
      end;
    end;
  end;
  OutText := '';
  Inserted := False;
  if (ViseIdx = -1) and (KeyIdx = -1) then
  begin
    OutText := '[vise]' + #13#10 + 'enable_overlay = true' + #13#10 + #13#10;
    Inserted := True;
  end;
  for I := 0 to N - 1 do
  begin
    if I = KeyIdx then
      OutText := OutText + 'enable_overlay = true' + #13#10
    else
      OutText := OutText + Lines[I] + #13#10;
    if (not Inserted) and (KeyIdx = -1) and (I = ViseIdx) then
    begin
      OutText := OutText + 'enable_overlay = true' + #13#10;
      Inserted := True;
    end;
  end;
  SaveStringToFile(IniPath, OutText, False);
end;

procedure RefreshGameStatus();
var
  G: string;
begin
  G := RemoveBackslashUnlessRoot(Trim(GameDirEdit.Text));
  if G = '' then
    GameStatusLbl.Caption := CustomMessage('GameMissing')
  else if EstZoneJeu(G) then
    GameStatusLbl.Caption := CustomMessage('GameFound') + ' ' + G
  else
    GameStatusLbl.Caption := CustomMessage('GameInvalid');
end;

procedure RefreshSmartDeps();
var
  D, Line1, Line2, Line3, Line4: string;
  HasVise, HasOv, HasMnk, HasVfs: Boolean;
begin
  D := AddBackslash(Racine(WizardForm.DirEdit.Text));
  HasVise := MoteurVise(D) or MoteurVise(D + 'native');
  HasOv := OverlayEnabledInFile(D + 'vise.ini') or (DirExists(D + 'native') and OverlayEnabledInFile(D + 'native\vise.ini'));
  HasMnk := FileExists(D + 'plugins\vise-mnk.asi') or FileExists(D + 'native\plugins\vise-mnk.asi');
  HasVfs := FileExists(D + 'plugins\vise-vfs.asi') or FileExists(D + 'native\plugins\vise-vfs.asi');

  { Component order: 0=mod (fixed), 1=dep_vise, 2=dep_overlay, 3=dep_mnk, 4=dep_vfs }
  if WizardForm.ComponentsList.Items.Count >= 5 then
  begin
    WizardForm.ComponentsList.Checked[1] := not HasVise;
    WizardForm.ComponentsList.Checked[2] := not HasOv;
    WizardForm.ComponentsList.Checked[3] := False;
    WizardForm.ComponentsList.Checked[4] := False;
  end;

  if HasVise then Line1 := CustomMessage('StPresent') else Line1 := CustomMessage('StMissing');
  if HasOv then Line2 := CustomMessage('StOverlayOn') else Line2 := CustomMessage('StOverlayOff');
  if HasMnk then Line3 := CustomMessage('StPresent') else Line3 := CustomMessage('StOptAbsent');
  if HasVfs then Line4 := CustomMessage('StPresent') else Line4 := CustomMessage('StOptAbsent');

  DepsStatusLbl.Caption := CustomMessage('DepsStatusTitle') + #13#10 +
    '  • VISE Runtime & Luau : ' + Line1 + #13#10 +
    '  • VISE Overlay HUD    : ' + Line2 + #13#10 +
    '  • vise-mnk.asi        : ' + Line3 + #13#10 +
    '  • vise-vfs.asi        : ' + Line4;

  LastDepsDir := D;
end;

procedure MontreDossier(Sender: TObject);
var
  D, G: string;
begin
  D := AddBackslash(Racine(WizardForm.DirEdit.Text));
  if EstLanceurTequila(D) then
  begin
    if MoteurVise(D) or MoteurVise(D + 'native') then
    begin
      LauncherStatusLbl.Caption := CustomMessage('FoundEngine');
      if MoteurVise(D) then LauncherStatusLbl.Caption := LauncherStatusLbl.Caption + ' [Classic]';
      if MoteurVise(D + 'native') then LauncherStatusLbl.Caption := LauncherStatusLbl.Caption + ' [Native]';
    end
    else
      LauncherStatusLbl.Caption := CustomMessage('FoundNoVise');
  end
  else
    LauncherStatusLbl.Caption := CustomMessage('NoLauncherShort');

  if (GameDirEdit <> nil) and (Trim(GameDirEdit.Text) = '') then
  begin
    G := DetectGameDir(D);
    if G <> '' then GameDirEdit.Text := G;
  end;
  if GameStatusLbl <> nil then RefreshGameStatus();
  if DepsStatusLbl <> nil then RefreshSmartDeps();
end;

procedure OnGameDirChange(Sender: TObject);
begin
  RefreshGameStatus();
end;

procedure OnBrowseGameClick(Sender: TObject);
var
  Dir: string;
begin
  Dir := RemoveBackslashUnlessRoot(Trim(GameDirEdit.Text));
  if BrowseForFolder(CustomMessage('BrowseGameTitle'), Dir, False) then
  begin
    GameDirEdit.Text := RemoveBackslashUnlessRoot(Dir);
    RefreshGameStatus();
  end;
end;

procedure InitializeWizard();
var
  TopY: Integer;
  G: string;
begin
  { Compact layout on SelectDirPage showing BOTH Launcher & GTA VI Game Zone }
  LauncherStatusLbl := TNewStaticText.Create(WizardForm);
  LauncherStatusLbl.Parent := WizardForm.SelectDirPage;
  LauncherStatusLbl.AutoSize := False;
  LauncherStatusLbl.WordWrap := True;
  LauncherStatusLbl.Left := WizardForm.DirEdit.Left;
  LauncherStatusLbl.Top := WizardForm.DirEdit.Top + WizardForm.DirEdit.Height + ScaleY(6);
  LauncherStatusLbl.Width := WizardForm.SelectDirPage.ClientWidth - LauncherStatusLbl.Left - ScaleX(4);
  LauncherStatusLbl.Height := ScaleY(28);

  TopY := LauncherStatusLbl.Top + LauncherStatusLbl.Height + ScaleY(6);

  GameLbl := TNewStaticText.Create(WizardForm);
  GameLbl.Parent := WizardForm.SelectDirPage;
  GameLbl.AutoSize := False;
  GameLbl.WordWrap := True;
  GameLbl.Left := WizardForm.DirEdit.Left;
  GameLbl.Top := TopY;
  GameLbl.Width := WizardForm.SelectDirPage.ClientWidth - GameLbl.Left - ScaleX(4);
  GameLbl.Height := ScaleY(16);
  GameLbl.Caption := CustomMessage('GameDirLbl');

  TopY := GameLbl.Top + GameLbl.Height + ScaleY(2);

  GameDirEdit := TNewEdit.Create(WizardForm);
  GameDirEdit.Parent := WizardForm.SelectDirPage;
  GameDirEdit.Left := WizardForm.DirEdit.Left;
  GameDirEdit.Top := TopY;
  GameDirEdit.Width := WizardForm.DirEdit.Width;
  GameDirEdit.Height := WizardForm.DirEdit.Height;
  GameDirEdit.OnChange := @OnGameDirChange;

  BtnBrowseGame := TNewButton.Create(WizardForm);
  BtnBrowseGame.Parent := WizardForm.SelectDirPage;
  BtnBrowseGame.Left := WizardForm.DirBrowseButton.Left;
  BtnBrowseGame.Top := TopY - ScaleY(1);
  BtnBrowseGame.Width := WizardForm.DirBrowseButton.Width;
  BtnBrowseGame.Height := WizardForm.DirBrowseButton.Height;
  BtnBrowseGame.Caption := CustomMessage('BrowseGame');
  BtnBrowseGame.OnClick := @OnBrowseGameClick;

  GameStatusLbl := TNewStaticText.Create(WizardForm);
  GameStatusLbl.Parent := WizardForm.SelectDirPage;
  GameStatusLbl.AutoSize := False;
  GameStatusLbl.WordWrap := True;
  GameStatusLbl.Left := WizardForm.DirEdit.Left;
  GameStatusLbl.Top := GameDirEdit.Top + GameDirEdit.Height + ScaleY(4);
  GameStatusLbl.Width := WizardForm.SelectDirPage.ClientWidth - GameStatusLbl.Left - ScaleX(4);
  GameStatusLbl.Height := ScaleY(26);

  { Dynamic dependency status summary on SelectComponentsPage }
  DepsStatusLbl := TNewStaticText.Create(WizardForm);
  DepsStatusLbl.Parent := WizardForm.SelectComponentsPage;
  DepsStatusLbl.AutoSize := False;
  DepsStatusLbl.WordWrap := True;
  DepsStatusLbl.Left := WizardForm.ComponentsList.Left;
  DepsStatusLbl.Top := WizardForm.ComponentsList.Top + WizardForm.ComponentsList.Height - ScaleY(76);
  DepsStatusLbl.Width := WizardForm.ComponentsList.Width;
  DepsStatusLbl.Height := ScaleY(74);
  WizardForm.ComponentsList.Height := WizardForm.ComponentsList.Height - ScaleY(82);

  G := DetectGameDir(WizardForm.DirEdit.Text);
  if G <> '' then GameDirEdit.Text := G;

  WizardForm.DirEdit.OnChange := @MontreDossier;
  MontreDossier(nil);
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if CurPageID = wpSelectComponents then
  begin
    if LastDepsDir <> AddBackslash(Racine(WizardForm.DirEdit.Text)) then
      RefreshSmartDeps();
  end;
end;

function JeuOuvert(Dossier: string): Boolean;
var
  Wmi, Service, Liste: Variant;
  D: string;
begin
  D := AddBackslash(Dossier);
  StringChangeEx(D, '\', '\\', True);
  StringChangeEx(D, '[', '[[]', True);
  StringChangeEx(D, '''', '\''', True);
  try
    Wmi := CreateOleObject('WbemScripting.SWbemLocator');
    Service := Wmi.ConnectServer('.', 'root\cimv2');
    Liste := Service.ExecQuery('SELECT Name FROM Win32_Process WHERE (ExecutablePath LIKE ''' + D + '%'' AND NOT Name LIKE ''%launcher%'') OR (Name = ''tequila.exe'' AND ExecutablePath IS NULL)');
    Result := Liste.Count > 0;
  except
    Result := False;
  end;
end;

function PasForzaVice(Dossier: string): Boolean;
begin
  Result := DirExists(Dossier) and (Pos('"forzavice"', Lowercase(Lit(AddBackslash(Dossier) + 'vise.mod.json'))) = 0);
end;

function Souci(Dossier: string): string;
var
  I: Integer;
  P: string;
begin
  Result := '';
  if not EstLanceurTequila(Dossier) then
  begin
    Result := CustomMessage('NoLauncher');
    Exit;
  end;
  for I := 0 to 1 do
  begin
    P := AddBackslash(Dossier);
    if I = 1 then P := P + 'native\';
    if MoteurVise(P) and PasForzaVice(P + 'packages\forzavice') then
      Result := FmtMessage(CustomMessage('NotOurs'), [P + 'packages\forzavice']);
  end;
  if (Result = '') and JeuOuvert(Dossier) then Result := CustomMessage('Running');
end;

function NextButtonClick(Page: Integer): Boolean;
var
  S: string;
begin
  Result := True;
  if Page = wpSelectDir then
  begin
    WizardForm.DirEdit.Text := Racine(WizardForm.DirEdit.Text);
    S := Souci(WizardDirValue);
    Result := (S = '');
    if not Result then
      SuppressibleMsgBox(S, mbError, MB_OK, IDOK)
    else
      RefreshSmartDeps();
  end
  else if Page = wpSelectComponents then
  begin
    if (not MoteurVise(WizardDirValue)) and (not MoteurVise(AddBackslash(WizardDirValue) + 'native')) and (not WizardIsComponentSelected('dep_vise')) then
    begin
      SuppressibleMsgBox(CustomMessage('NeedVise'), mbError, MB_OK, IDOK);
      Result := False;
    end;
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): string;
begin
  Result := Souci(WizardDirValue);
end;

function JsonEscape(const S: string): string;
begin
  Result := S;
  StringChangeEx(Result, '\', '\\', True);
  StringChangeEx(Result, '"', '\"', True);
end;

procedure WriteCompanionConfig(const LauncherDir, GameDir: string);
var
  CfgDir, CfgFile, EngineName, StoragePath, Body: string;
begin
  CfgDir := ExpandConstant('{userappdata}\ForzaVICE');
  ForceDirectories(CfgDir);
  if TargetNative() then
  begin
    EngineName := 'native';
    StoragePath := AddBackslash(LauncherDir) + 'native\scripts\.data\forzavice.json';
  end
  else
  begin
    EngineName := 'classic';
    StoragePath := AddBackslash(LauncherDir) + 'scripts\.data\forzavice.json';
  end;
  CfgFile := CfgDir + '\companion-config.json';
  Body := '{' + #13#10
    + '  "launcher_dir": "' + JsonEscape(RemoveBackslashUnlessRoot(LauncherDir)) + '",' + #13#10
    + '  "game_dir": "' + JsonEscape(RemoveBackslashUnlessRoot(GameDir)) + '",' + #13#10
    + '  "engine": "' + EngineName + '",' + #13#10
    + '  "storage_path": "' + JsonEscape(StoragePath) + '"' + #13#10
    + '}' + #13#10;
  SaveStringToFile(CfgFile, UTF8Encode(Body), False);
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Rac, G, Gd: string;
begin
  if CurStep <> ssPostInstall then Exit;
  Rac := AddBackslash(WizardDirValue);

  { Safely patch or create vise.ini if dep_overlay is selected }
  if WizardIsComponentSelected('dep_overlay') then
  begin
    if TargetClassic() then PatchViseIni(Rac + 'vise.ini');
    if TargetNative() then PatchViseIni(Rac + 'native\vise.ini');
  end;

  { Write game-dir.txt ONLY if missing and confirmed game dir is valid & distinct from launcher }
  G := RemoveBackslashUnlessRoot(Trim(GameDirEdit.Text));
  if EstZoneJeu(G) and (not EstZoneJeu(Rac)) then
  begin
    Gd := Rac + 'game-dir.txt';
    if not FileExists(Gd) then
      SaveStringToFile(Gd, UTF8Encode(G), False);
  end;

  { Always write companion-config.json so ForzaVICE Companion knows exact launcher & game paths }
  WriteCompanionConfig(Rac, G);
end;

function InitializeUninstall(): Boolean;
begin
  Result := True;
end;
