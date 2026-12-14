program EduQuest;

{$mode objfpc}{$H+}
{$POINTERMATH ON}
{$UNITPATH units}
{$INCLUDEPATH units}

uses
  SysUtils, Math, SDL3, SDL3_ttf;

const
  BOSS_W = 70;
  BOSS_H = 70;
  BOSS_MAX_HP = 5;
  MAX_ENEMY_BULLETS = 10;
  ENEMY_BULLET_SIZE = 12;
  ENEMY_BULLET_SPEED = 4.0;
  MAX_MINIONS = 4;       { jumlah maksimal anak bos di layar }
  MINION_W = 22;
  MINION_H = 22;
  MINION_SPEED = 1.6;
  MAX_WEAPON = 3;        { level senjata maksimal }
  BONUS_SCORE = 15;      { skor tambahan jika kuis dijawab benar }
  PLAYER_MAX_LIVES = 3;
  MAX_BULLETS = 30;
  BULLET_SPEED = 10.0;
  BULLET_SIZE = 10;
  SCREEN_W = 960;
  SCREEN_H = 600;
  GROUND_Y = 500;
  PLAYER_W = 38;
  PLAYER_H = 48;
  GRAVITY = 0.65;
  JUMP_POWER = -14.0;
  MAX_PLAT = 5;
  RATE = 22050;
  NOTE_SAMPLES = RATE * 22 div 100;
  CHUNK = 1024;
  MAX_Q = 200;   { kapasitas maksimal bank soal }
  QPL = 5;       { jumlah soal per level }


type
  TBullet = record
    X, Y: Single;
    VX: Single;
    Active: Boolean;
  end;

    TEnemyBullet = record
    X, Y: Single;
    VX, VY: Single;
    Active: Boolean;
  end;

  TMinion = record
    X, Y: Single;
    Active: Boolean;
  end;

  TQuestion = record
    Text: string;
    A, B, C: string;
    Correct: Integer;
  end;

  TPlatform = record
    X, Y, W: Single;
  end;


var
  PlayerX, PlayerY, VelocityY: Single;
  Bullets: array[1..MAX_BULLETS] of TBullet;
  PlayerFacing: Integer;

var
  Window: PSDL_Window = nil;
  Renderer: PSDL_Renderer = nil;
  Font: PTTF_Font = nil;
  Event: TSDL_Event;

  Running, Jumping, QuizOpen, GameOver, GameWon: Boolean;

  InMenu: Boolean = True;   { True = sedang di menu awal }
  Paused: Boolean = False;  { True = game sedang di-pause }
  MenuSel: Integer = 0;     { 0 = Play, 1 = Keluar }
  Tick: Integer = 0;        { penghitung frame untuk animasi }
  BigFont: PTTF_Font = nil;
  MidFont: PTTF_Font = nil;

  Score, Level, QuestionIndex, CorrectInLevel: Integer;
  AnsweredInLevel: Integer;   { jumlah soal yang sudah dijawab di level ini }
  WeaponLevel: Integer;       { 1 = tembak tunggal, 2 = ganda, 3 = tiga arah }
  Questions: array[1..MAX_Q] of TQuestion;
  QuestionCount, TotalLevels: Integer;
  Plats: array[1..MAX_PLAT] of TPlatform;
  PlatCount: Integer;
  CoinRect: TSDL_FRect;
  CoinTaken: Boolean;
  KeyState: PBoolean;
  KeyCount: Integer;
  FontPath: string;
  AudioStream: PSDL_AudioStream = nil;
  MusicOn: Boolean = True;
  MusicPos: Integer = 0;

  PhaseM, PhaseB, PhaseS: Double;
  SfxKind, SfxPos, SfxLen: Integer;

  BossX, BossY: Single;
  BossHP: Integer;
  BossActive: Boolean;

    EnemyBullets: array[1..MAX_ENEMY_BULLETS] of TEnemyBullet;
  Minions: array[1..MAX_MINIONS] of TMinion;
  MinionSpawnCooldown: Integer;
  PlayerLives: Integer;
  PlayerInvuln: Integer;
  BossShootCooldown: Integer;

const
  MelodyFreq: array[0..31] of Single = (
    659.25, 659.25, 783.99, 659.25, 523.25, 587.33, 659.25, 0,
    698.46, 698.46, 880.00, 698.46, 587.33, 659.25, 698.46, 0,
    783.99, 783.99, 987.77, 783.99, 659.25, 698.46, 783.99, 0,
    1046.50, 783.99, 659.25, 783.99, 523.25, 0, 523.25, 0);
  BassFreq: array[0..7] of Single = (
    130.81, 130.81, 174.61, 174.61, 196.00, 196.00, 130.81, 130.81);

function Sq(P: Double): Double;
begin
  if P < 0.5 then Result := 1 else Result := -1;
end;

{ Efek suara: 1=lompat, 2=koin, 3=benar, 4=salah }
procedure PlaySfx(Kind: Integer);
begin
  SfxKind := Kind;
  SfxPos := 0;
  case Kind of
    1: SfxLen := RATE * 15 div 100;
    2: SfxLen := RATE * 18 div 100;
    3: SfxLen := RATE * 50 div 100;
    4: SfxLen := RATE * 35 div 100;
  else
    SfxLen := 0;
  end;
end;

function SfxFreq: Double;
var
  T: Double;
  Q: Integer;
begin
  Result := 0;
  if SfxLen <= 0 then Exit;
  T := SfxPos / SfxLen;
  case SfxKind of
    1: Result := 300 + 400 * T;
    2: if T < 0.5 then Result := 988 else Result := 1319;
    3: begin
         Q := Trunc(T * 4);
         case Q of
           0: Result := 523.25;
           1: Result := 659.25;
           2: Result := 783.99;
         else
           Result := 1046.50;
         end;
       end;
    4: Result := 160 - 50 * T;
  end;
end;

procedure GenChunk;
var
  Buf: array[0..CHUNK - 1] of SmallInt;
  I, NoteIdx, InNote: Integer;
  F, Env, V: Double;
begin
  for I := 0 to CHUNK - 1 do
  begin
    V := 0;
    NoteIdx := (MusicPos div NOTE_SAMPLES) mod 32;
    InNote := MusicPos mod NOTE_SAMPLES;
    if MusicOn then
    begin
      Env := 1.0 - 0.6 * (InNote / NOTE_SAMPLES);
      F := MelodyFreq[NoteIdx];
      if F > 0 then
      begin
        PhaseM := PhaseM + F / RATE;
        if PhaseM >= 1 then PhaseM := PhaseM - 1;
        V := V + Sq(PhaseM) * 1800 * Env;
      end;
      F := BassFreq[NoteIdx div 4];
      PhaseB := PhaseB + F / RATE;
      if PhaseB >= 1 then PhaseB := PhaseB - 1;
      V := V + Sq(PhaseB) * 1300;
    end;
    Inc(MusicPos);
    if MusicPos >= NOTE_SAMPLES * 32 then MusicPos := 0;

    if SfxPos < SfxLen then
    begin
      F := SfxFreq;
      PhaseS := PhaseS + F / RATE;
      if PhaseS >= 1 then PhaseS := PhaseS - 1;
      V := V + Sq(PhaseS) * 3500 * (1.0 - SfxPos / SfxLen);
      Inc(SfxPos);
    end;
    Buf[I] := Round(V);
  end;
  SDL_PutAudioStreamData(AudioStream, @Buf[0], SizeOf(Buf));
end;

procedure FeedAudio;
var
  Guard: Integer;
begin
  if AudioStream = nil then Exit;
  Guard := 0;
  while (SDL_GetAudioStreamQueued(AudioStream) < 5000) and (Guard < 8) do
  begin
    GenChunk;
    Inc(Guard);
  end;
end;

procedure InitAudio;
var
  Spec: TSDL_AudioSpec;
begin
  Spec.format := SDL_AUDIO_S16;
  Spec.channels := 1;
  Spec.freq := RATE;
  AudioStream := SDL_OpenAudioDeviceStream(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, @Spec, nil, nil);
  if AudioStream = nil then
    WriteLn('Peringatan: audio gagal dibuka: ', SDL_GetError)
  else
    SDL_ResumeAudioStreamDevice(AudioStream);
end;

procedure SetColor(R, G, B: Byte);
begin
  SDL_SetRenderDrawColor(Renderer, R, G, B, SDL_ALPHA_OPAQUE);
end;

{ Gambar teks dengan font tertentu.
  Center = True : X dipakai sebagai titik tengah teks.
  Shadow = True : teks diberi bayangan gelap agar mudah dibaca. }
procedure DrawTextEx(F: PTTF_Font; const S: string; X, Y: Integer;
  R, G, B: Byte; Center, Shadow: Boolean);
var
  Surface: PSDL_Surface;
  Texture: PSDL_Texture;
  Dest: TSDL_FRect;
  Col: TSDL_Color;
  Pass: Integer;
begin
  if F = nil then F := Font;
  if (F = nil) or (S = '') then Exit;
  for Pass := 0 to 1 do
  begin
    if (Pass = 0) and (not Shadow) then Continue;
    if Pass = 0 then
    begin
      Col.r := 10; Col.g := 15; Col.b := 35;
    end
    else
    begin
      Col.r := R; Col.g := G; Col.b := B;
    end;
    Col.a := 255;
    Surface := TTF_RenderText_Blended(F, PChar(S), Length(S), Col);
    if Surface = nil then Continue;
    Texture := SDL_CreateTextureFromSurface(Renderer, Surface);
    if Texture <> nil then
    begin
      Dest.x := X;
      if Center then Dest.x := X - Surface^.w / 2;
      Dest.y := Y;
      if Pass = 0 then
      begin
        Dest.x := Dest.x + 2;
        Dest.y := Dest.y + 2;
      end;
      Dest.w := Surface^.w; Dest.h := Surface^.h;
      SDL_RenderTexture(Renderer, Texture, nil, @Dest);
      SDL_DestroyTexture(Texture);
    end;
    SDL_DestroySurface(Surface);
  end;
end;

procedure DrawLabel(const S: string; X, Y: Integer; R, G, B: Byte);
begin
  DrawTextEx(Font, S, X, Y, R, G, B, False, False);
end;

procedure FillBox(X, Y, W, H: Single; R, G, B: Byte);
var
  Rect: TSDL_FRect;
begin
  Rect.x := X; Rect.y := Y; Rect.w := W; Rect.h := H;
  SetColor(R, G, B);
  SDL_RenderFillRect(Renderer, @Rect);
end;

{ Persegi dengan sudut dipotong (kesan membulat) }
procedure FillRound(X, Y, W, H: Single; R, G, B: Byte);
begin
  FillBox(X + 3, Y, W - 6, H, R, G, B);
  FillBox(X, Y + 3, W, H - 6, R, G, B);
  FillBox(X + 1, Y + 1, W - 2, H - 2, R, G, B);
end;

{ Lingkaran penuh }
procedure FillCircle(CX, CY, Rad: Integer; R, G, B: Byte);
var
  Dy, W: Integer;
begin
  for Dy := -Rad to Rad do
  begin
    W := Trunc(Sqrt(Rad * Rad - Dy * Dy));
    FillBox(CX - W, CY + Dy, W * 2 + 1, 1, R, G, B);
  end;
end;

{ Panel dengan bayangan, bingkai, dan isi }
procedure DrawPanel(X, Y, W, H: Single; BR, BG, BB, FR, FG, FB: Byte);
begin
  FillRound(X + 5, Y + 6, W, H, 10, 15, 35);
  FillRound(X, Y, W, H, BR, BG, BB);
  FillRound(X + 4, Y + 4, W - 8, H - 8, FR, FG, FB);
end;

{ Gelapkan seluruh layar (transparan) di belakang kotak dialog }
procedure DimScreen(Alpha: Byte);
var
  Rect: TSDL_FRect;
begin
  SDL_SetRenderDrawBlendMode(Renderer, SDL_BLENDMODE_BLEND);
  SDL_SetRenderDrawColor(Renderer, 8, 12, 30, Alpha);
  Rect.x := 0; Rect.y := 0; Rect.w := SCREEN_W; Rect.h := SCREEN_H;
  SDL_RenderFillRect(Renderer, @Rect);
  SDL_SetRenderDrawBlendMode(Renderer, SDL_BLENDMODE_NONE);
end;

{ Ikon nyawa berbentuk hati }
procedure DrawHeart(X, Y: Integer; Full: Boolean);
var
  K: Integer;
  R, G, B: Byte;
begin
  if Full then
  begin R := 235; G := 50; B := 70; end
  else
  begin R := 70; G := 75; B := 100; end;
  FillCircle(X + 6, Y + 6, 6, R, G, B);
  FillCircle(X + 16, Y + 6, 6, R, G, B);
  for K := 0 to 10 do
    FillBox(X + K, Y + 7 + K, 22 - 2 * K, 1, R, G, B);
  if Full then FillBox(X + 4, Y + 3, 3, 3, 255, 170, 180);
end;

{ Panah kecil penunjuk tombol menu yang dipilih }
procedure DrawArrow(X, CY: Integer);
var
  K: Integer;
begin
  for K := 0 to 9 do
    FillBox(X + K, CY - (10 - K), 1, (10 - K) * 2, 255, 255, 255);
end;

{ Karakter pemain }
procedure DrawPlayerSprite(X, Y: Single; Facing: Integer);
var
  EyeX, GunX: Single;
begin
  { kaki }
  FillBox(X + 7, Y + 38, 10, 10, 35, 45, 95);
  FillBox(X + 21, Y + 38, 10, 10, 35, 45, 95);
  FillBox(X + 5, Y + 45, 13, 3, 25, 25, 40);
  FillBox(X + 20, Y + 45, 13, 3, 25, 25, 40);
  { badan }
  FillRound(X + 2, Y + 20, 34, 20, 40, 75, 210);
  FillBox(X + 4, Y + 22, 30, 4, 80, 120, 245);
  FillBox(X + 2, Y + 33, 34, 3, 28, 52, 150);
  { kepala dan rambut }
  FillRound(X + 5, Y, 28, 22, 255, 220, 170);
  FillBox(X + 4, Y - 1, 30, 8, 80, 45, 25);
  { mata dan senjata mengikuti arah hadap }
  if Facing >= 0 then
  begin
    EyeX := X + 21;
    GunX := X + PLAYER_W - 6;
  end
  else
  begin
    EyeX := X + 8;
    GunX := X - 10;
  end;
  FillBox(EyeX, Y + 11, 4, 5, 30, 30, 40);
  FillBox(EyeX + 7, Y + 11, 4, 5, 30, 30, 40);
  FillBox(GunX, Y + 26, 16, 6, 70, 75, 90);
  FillBox(GunX, Y + 26, 16, 2, 110, 115, 135);
end;

{ Bos: matanya menoleh ke arah pemain (LookX = posisi X pemain) }
procedure DrawBossSprite(X, Y, LookX: Single);
var
  Px: Single;
  K: Integer;
begin
  { tanduk }
  FillBox(X + 6, Y - 14, 8, 14, 240, 230, 200);
  FillBox(X + 8, Y - 18, 4, 6, 240, 230, 200);
  FillBox(X + BOSS_W - 14, Y - 14, 8, 14, 240, 230, 200);
  FillBox(X + BOSS_W - 12, Y - 18, 4, 6, 240, 230, 200);
  { badan }
  FillRound(X, Y, BOSS_W, BOSS_H, 90, 25, 130);
  FillRound(X + 4, Y + 4, BOSS_W - 8, BOSS_H - 8, 145, 45, 190);
  FillBox(X + 8, Y + 6, BOSS_W - 16, 5, 175, 85, 220);
  { alis marah }
  FillBox(X + 9, Y + 14, 18, 4, 40, 10, 60);
  FillBox(X + 43, Y + 14, 18, 4, 40, 10, 60);
  { mata }
  FillBox(X + 10, Y + 20, 16, 16, 255, 255, 255);
  FillBox(X + 44, Y + 20, 16, 16, 255, 255, 255);
  if LookX < X then Px := 0 else Px := 6;
  FillBox(X + 12 + Px, Y + 24, 8, 9, 220, 20, 30);
  FillBox(X + 46 + Px, Y + 24, 8, 9, 220, 20, 30);
  { mulut bergigi }
  FillBox(X + 14, Y + 46, 42, 14, 40, 10, 55);
  for K := 0 to 3 do
    FillBox(X + 17 + K * 10, Y + 46, 6, 6, 255, 255, 255);
end;

{ Anak bos }
procedure DrawMinionSprite(X, Y: Single);
begin
  FillRound(X, Y, MINION_W, MINION_H, 150, 60, 15);
  FillRound(X + 2, Y + 2, MINION_W - 4, MINION_H - 4, 240, 125, 40);
  FillBox(X + 4, Y + 4, 6, 2, 90, 30, 10);
  FillBox(X + 12, Y + 4, 6, 2, 90, 30, 10);
  FillBox(X + 3, Y + 7, 6, 6, 255, 255, 255);
  FillBox(X + 13, Y + 7, 6, 6, 255, 255, 255);
  FillBox(X + 5, Y + 9, 3, 3, 20, 20, 20);
  FillBox(X + 15, Y + 9, 3, 3, 20, 20, 20);
  FillBox(X + 6, Y + 16, 10, 3, 60, 20, 10);
end;

{ Latar: langit gradasi, matahari, awan bergerak, bukit, dan tanah }
procedure DrawBackground;
var
  I, CX, CY: Integer;
  T: Single;
begin
  for I := 0 to 29 do
  begin
    T := I / 29;
    FillBox(0, I * 15, SCREEN_W, 15,
      Round(85 + 120 * T), Round(165 + 70 * T), 255);
  end;

  { matahari }
  FillCircle(860, 150, 52, 255, 238, 170);
  FillCircle(860, 150, 38, 255, 250, 215);

  { awan }
  for I := 0 to 2 do
  begin
    CX := ((Tick div 4) + I * 340) mod (SCREEN_W + 240) - 120;
    CY := 130 + (I * 37) mod 80;
    FillCircle(CX, CY, 18, 250, 252, 255);
    FillCircle(CX + 24, CY - 9, 24, 250, 252, 255);
    FillCircle(CX + 50, CY, 18, 250, 252, 255);
    FillBox(CX, CY, 50, 18, 250, 252, 255);
  end;

  { bukit }
  FillCircle(150, 540, 150, 120, 205, 135);
  FillCircle(520, 560, 170, 120, 205, 135);
  FillCircle(880, 540, 140, 120, 205, 135);
  FillCircle(330, 560, 120, 80, 185, 100);
  FillCircle(720, 560, 130, 80, 185, 100);

  { tanah dan rumput }
  FillBox(0, GROUND_Y, SCREEN_W, SCREEN_H - GROUND_Y, 112, 76, 48);
  I := 0;
  while I < SCREEN_W do
  begin
    FillBox(I + 10, GROUND_Y + 30, 14, 7, 94, 62, 38);
    FillBox(I + 38, GROUND_Y + 60, 18, 7, 126, 88, 56);
    Inc(I, 60);
  end;
  FillBox(0, GROUND_Y, SCREEN_W, 12, 62, 160, 72);
  FillBox(0, GROUND_Y, SCREEN_W, 4, 105, 205, 100);
  FillBox(0, GROUND_Y + 12, SCREEN_W, 3, 45, 110, 55);
end;

procedure AddPlat(I: Integer; X, Y, W: Single);
begin
  Plats[I].X := X; Plats[I].Y := Y; Plats[I].W := W;
end;

{ Tata letak 1..3 dipakai bergilir untuk level berapa pun }
function LayoutOf(L: Integer): Integer;
begin
  Result := ((L - 1) mod 3) + 1;
end;

{ Jumlah soal pada level L (level terakhir boleh kurang dari QPL) }
function LevelQCount(L: Integer): Integer;
begin
  Result := QuestionCount - (L - 1) * QPL;
  if Result > QPL then Result := QPL;
  if Result < 1 then Result := 1;
end;

{ Munculkan satu anak bos di sebelah kiri bos }
procedure SpawnMinion;
var
  I: Integer;
begin
  for I := 1 to MAX_MINIONS do
    if not Minions[I].Active then
    begin
      Minions[I].X := BossX - MINION_W;
      Minions[I].Y := GROUND_Y - MINION_H;
      Minions[I].Active := True;
      Break;
    end;
end;

procedure SetupLevel;
var
  I: Integer;
begin
  case LayoutOf(Level) of
    1: begin
         PlatCount := 3;
         AddPlat(1, 250, 390, 120); AddPlat(2, 440, 330, 120); AddPlat(3, 650, 385, 120);
       end;
    2: begin
         PlatCount := 4;
         AddPlat(1, 220, 365, 105); AddPlat(2, 390, 300, 105);
         AddPlat(3, 570, 350, 105); AddPlat(4, 740, 285, 105);
       end;
  else
    begin
      PlatCount := 5;
      AddPlat(1, 180, 350, 95); AddPlat(2, 340, 285, 95); AddPlat(3, 500, 330, 95);
      AddPlat(4, 660, 260, 95); AddPlat(5, 800, 340, 95);
    end;
  end;
  CoinTaken := False;
  CoinRect.x := 790 - (LayoutOf(Level) * 30);
  CoinRect.y := 470;
  CoinRect.w := 24;
  CoinRect.h := 24;

  { Memunculkan bos baru pada setiap pertarungan }
  BossX := 760;
  BossY := GROUND_Y - BOSS_H;
  BossHP := BOSS_MAX_HP;
  BossActive := True;
    { Bersihkan peluru bos saat memasuki pertarungan baru }
  for I := 1 to MAX_ENEMY_BULLETS do
    EnemyBullets[I].Active := False;

  { Bersihkan anak bos, lalu mulai hitung mundur munculnya anak bos }
  for I := 1 to MAX_MINIONS do
    Minions[I].Active := False;
  MinionSpawnCooldown := 40;

  BossShootCooldown := 60;
  PlayerInvuln := 0;

end;

{ Tambah satu soal ke bank soal }
procedure AddQ(const T, A, B, C: string; Correct: Integer);
begin
  if QuestionCount >= MAX_Q then Exit;
  Inc(QuestionCount);
  Questions[QuestionCount].Text := T;
  Questions[QuestionCount].A := A;
  Questions[QuestionCount].B := B;
  Questions[QuestionCount].C := C;
  Questions[QuestionCount].Correct := Correct;
end;

procedure InitQuestions;
begin
  QuestionCount := 0;

  { Level 1: Matematika Dasar }
  AddQ('5 + 5 = ?', 'A. 10', 'B. 15', 'C. 20', 1);
  AddQ('10 x 2 = ?', 'A. 15', 'B. 20', 'C. 25', 2);
  AddQ('20 - 8 = ?', 'A. 10', 'B. 12', 'C. 15', 2);
  AddQ('100 dibagi 2 = ?', 'A. 25', 'B. 50', 'C. 75', 2);
  AddQ('3 + 4 = ?', 'A. 6', 'B. 7', 'C. 8', 2);

  { Level 2: Pengetahuan Umum }
  AddQ('Planet tempat manusia tinggal?', 'A. Mars', 'B. Bumi', 'C. Venus', 2);
  AddQ('Hewan yang menghasilkan susu?', 'A. Sapi', 'B. Ayam', 'C. Ikan', 1);
  AddQ('Warna daun pada umumnya?', 'A. Merah', 'B. Biru', 'C. Hijau', 3);
  AddQ('Matahari terbit dari arah?', 'A. Barat', 'B. Timur', 'C. Selatan', 2);
  AddQ('Alat untuk melihat waktu?', 'A. Jam', 'B. Buku', 'C. Pensil', 1);

  { Level 3: Bahasa dan Kehidupan Sehari-hari }
  AddQ('Bahasa Inggris dari apel?', 'A. Apple', 'B. Orange', 'C. Mango', 1);
  AddQ('Lawan kata besar?', 'A. Tinggi', 'B. Kecil', 'C. Panjang', 2);
  AddQ('Jumlah hari dalam seminggu?', 'A. 5', 'B. 6', 'C. 7', 3);
  AddQ('Alat untuk menulis?', 'A. Sendok', 'B. Pensil', 'C. Piring', 2);
  AddQ('Bahasa Inggris dari kucing?', 'A. Dog', 'B. Bird', 'C. Cat', 3);

  { Setiap 5 soal menjadi 1 level }
  TotalLevels := (QuestionCount + QPL - 1) div QPL;
  if TotalLevels < 1 then TotalLevels := 1;
end;


procedure UpdateBullets;
var
  I, J: Integer;
begin
  for I := 1 to MAX_BULLETS do
  begin
    if Bullets[I].Active then
    begin
      Bullets[I].X := Bullets[I].X + Bullets[I].VX;

      { Periksa tabrakan peluru dengan bos }
      if BossActive and
         (Bullets[I].X + BULLET_SIZE >= BossX) and
         (Bullets[I].X <= BossX + BOSS_W) and
         (Bullets[I].Y + 4 >= BossY) and
         (Bullets[I].Y <= BossY + BOSS_H) then
      begin
        Bullets[I].Active := False;
        Dec(BossHP);

        if BossHP <= 0 then
        begin
          BossHP := 0;
          BossActive := False;

          { Bos kalah: anak bos dan peluru bos ikut hilang }
          for J := 1 to MAX_MINIONS do
            Minions[J].Active := False;
          for J := 1 to MAX_ENEMY_BULLETS do
            EnemyBullets[J].Active := False;

          { Kuis langsung terbuka setelah bos dikalahkan }
          QuestionIndex :=
            (Level - 1) * QPL + AnsweredInLevel + 1;

          if QuestionIndex > QuestionCount then
            QuestionIndex := QuestionCount;

          QuizOpen := True;
          SDL_SetWindowTitle(
            Window, 'EduQuest - Bos dikalahkan! Jawab kuis!'
          );
        end;
      end;

      { Periksa tabrakan peluru dengan anak bos }
      for J := 1 to MAX_MINIONS do
        if Bullets[I].Active and Minions[J].Active and
           (Bullets[I].X + BULLET_SIZE >= Minions[J].X) and
           (Bullets[I].X <= Minions[J].X + MINION_W) and
           (Bullets[I].Y + 4 >= Minions[J].Y) and
           (Bullets[I].Y <= Minions[J].Y + MINION_H) then
        begin
          Bullets[I].Active := False;
          Minions[J].Active := False;
          Inc(Score, 2);
          PlaySfx(2);
        end;

      { Nonaktifkan peluru jika keluar layar }
      if (Bullets[I].X < 0) or
         (Bullets[I].X > SCREEN_W) then
        Bullets[I].Active := False;
    end;
  end;
end;

procedure UpdateBossAttack;
var
  I: Integer;
  DX, DY, Distance: Single;
begin
if PlayerLives <= 0 then
begin
  PlayerLives := 0;
  GameOver := True;
  QuizOpen := False;

  SDL_SetWindowTitle(
    Window, 'EduQuest - Game Over!'
  );
end;
  { Hitung mundur waktu kebal pemain }
  if PlayerInvuln > 0 then
    Dec(PlayerInvuln);

  { Bos menembak berkala selama masih hidup }
  if BossActive then
  begin
    if BossShootCooldown > 0 then
      Dec(BossShootCooldown);

    if BossShootCooldown <= 0 then
    begin
      for I := 1 to MAX_ENEMY_BULLETS do
      begin
        if not EnemyBullets[I].Active then
        begin
          { Peluru dimulai dari tengah bos }
          EnemyBullets[I].X := BossX + BOSS_W / 2;
          EnemyBullets[I].Y := BossY + BOSS_H / 2;

          { Arahkan ke tengah posisi pemain saat ditembakkan }
          DX := (PlayerX + PLAYER_W / 2) - EnemyBullets[I].X;
          DY := (PlayerY + PLAYER_H / 2) - EnemyBullets[I].Y;

          Distance := Sqrt(DX * DX + DY * DY);

          if Distance < 1 then
            Distance := 1;

          EnemyBullets[I].VX :=
            DX / Distance * ENEMY_BULLET_SPEED;
          EnemyBullets[I].VY :=
            DY / Distance * ENEMY_BULLET_SPEED;

          EnemyBullets[I].Active := True;

          { Jeda sebelum bos menembak lagi }
          BossShootCooldown := 75;
          Break;
        end;
      end;
    end;
  end;

  { Gerakkan peluru bos dan periksa tabrakan }
  for I := 1 to MAX_ENEMY_BULLETS do
  begin
    if EnemyBullets[I].Active then
    begin
      EnemyBullets[I].X :=
        EnemyBullets[I].X + EnemyBullets[I].VX;
      EnemyBullets[I].Y :=
        EnemyBullets[I].Y + EnemyBullets[I].VY;

      { Periksa apakah peluru mengenai pemain }
      if (PlayerInvuln = 0) and
         (EnemyBullets[I].X + ENEMY_BULLET_SIZE >= PlayerX) and
         (EnemyBullets[I].X <= PlayerX + PLAYER_W) and
         (EnemyBullets[I].Y + ENEMY_BULLET_SIZE >= PlayerY) and
         (EnemyBullets[I].Y <= PlayerY + PLAYER_H) then
      begin
        EnemyBullets[I].Active := False;

        Dec(PlayerLives);
        PlayerInvuln := 60;

        PlaySfx(4);

        if PlayerLives <= 0 then
        begin
          PlayerLives := 0;
          GameOver := True;

          SDL_SetWindowTitle(
            Window, 'EduQuest - Game Over!'
          );
        end;
      end;

      { Hapus peluru yang sudah keluar dari layar }
      if (EnemyBullets[I].X < 0) or
         (EnemyBullets[I].X > SCREEN_W) or
         (EnemyBullets[I].Y < 0) or
         (EnemyBullets[I].Y > SCREEN_H) then
        EnemyBullets[I].Active := False;
    end;
  end;
end;

{ Anak bos: muncul berkala, berjalan mengejar pemain, hilang jika kena tembak }
procedure UpdateMinions;
var
  I: Integer;
  Diff: Single;
begin
  if BossActive then
  begin
    if MinionSpawnCooldown > 0 then
      Dec(MinionSpawnCooldown);

    if MinionSpawnCooldown <= 0 then
    begin
      SpawnMinion;
      MinionSpawnCooldown := 180;
    end;
  end;

  for I := 1 to MAX_MINIONS do
  begin
    if Minions[I].Active then
    begin
      Diff := (PlayerX + PLAYER_W / 2) - (Minions[I].X + MINION_W / 2);
      if Diff > 2 then
        Minions[I].X := Minions[I].X + MINION_SPEED
      else if Diff < -2 then
        Minions[I].X := Minions[I].X - MINION_SPEED;

      { Periksa apakah anak bos menyentuh pemain }
      if (PlayerInvuln = 0) and
         (Minions[I].X + MINION_W >= PlayerX) and
         (Minions[I].X <= PlayerX + PLAYER_W) and
         (Minions[I].Y + MINION_H >= PlayerY) and
         (Minions[I].Y <= PlayerY + PLAYER_H) then
      begin
        Minions[I].Active := False;

        Dec(PlayerLives);
        PlayerInvuln := 60;

        PlaySfx(4);

        if PlayerLives <= 0 then
        begin
          PlayerLives := 0;
          GameOver := True;

          SDL_SetWindowTitle(
            Window, 'EduQuest - Game Over!'
          );
        end;
      end;
    end;
  end;
end;

{ Tembak satu peluru dengan geseran vertikal OffsetY }
procedure FireBullet(OffsetY: Single);
var
  I: Integer;
begin
  for I := 1 to MAX_BULLETS do
  begin
    if not Bullets[I].Active then
    begin
      Bullets[I].Active := True;
      Bullets[I].Y := PlayerY + PLAYER_H / 2 + OffsetY;

      if PlayerFacing >= 0 then
      begin
        Bullets[I].X := PlayerX + PLAYER_W;
        Bullets[I].VX := BULLET_SPEED;
      end
      else
      begin
        Bullets[I].X := PlayerX - BULLET_SIZE;
        Bullets[I].VX := -BULLET_SPEED;
      end;

      Break;
    end;
  end;
end;

{ Jumlah peluru sekali tembak mengikuti level senjata }
procedure ShootBullet;
var
  K: Integer;
begin
  for K := 0 to WeaponLevel - 1 do
    FireBullet((K * 2 - (WeaponLevel - 1)) * 6);
end;

procedure ResetPlayer;
begin
  PlayerX := 60; PlayerY := GROUND_Y - PLAYER_H;
  VelocityY := 0; Jumping := False;
end;


procedure NewGame;
var
  I: Integer;
begin
  PlayerFacing := 1;

  for I := 1 to MAX_BULLETS do
    Bullets[I].Active := False;

  Score := 0;
  Level := 1;
  WeaponLevel := 1;
  AnsweredInLevel := 0;

  PlayerLives := PLAYER_MAX_LIVES;
  PlayerInvuln := 0;
  BossShootCooldown := 60;
  GameOver := False;
  CorrectInLevel := 0;
  QuestionIndex := 1;
  GameWon := False;
  QuizOpen := False;
  Paused := False;

  SetupLevel;
  ResetPlayer;
  SDL_SetWindowTitle(Window, 'EduQuest - Petualangan Pintar');
end;


{ Buang awalan "A. " dari teks pilihan karena huruf sudah ada di lencana }
function OptText(const S: string): string;
begin
  if (Length(S) >= 3) and (S[2] = '.') then
    Result := Copy(S, 4, Length(S))
  else
    Result := S;
end;

procedure DrawWorld;
var
  I, CX, CY: Integer;
  PR, PG, PB: Byte;
  BR, BG, BB: Byte;
  Ratio: Double;
begin
  DrawBackground;

  { platform }
  case LayoutOf(Level) of
    1: begin PR := 230; PG := 170; PB := 65; end;
    2: begin PR := 195; PG := 115; PB := 240; end;
  else
    begin PR := 255; PG := 115; PB := 115; end;
  end;
  for I := 1 to PlatCount do
  begin
    FillRound(Plats[I].X, Plats[I].Y, Plats[I].W, 18,
      PR * 3 div 5, PG * 3 div 5, PB * 3 div 5);
    FillRound(Plats[I].X + 2, Plats[I].Y + 2, Plats[I].W - 4, 14, PR, PG, PB);
    FillBox(Plats[I].X + 5, Plats[I].Y + 3, Plats[I].W - 10, 4,
      Byte(Min(255, PR + 45)), Byte(Min(255, PG + 45)), Byte(Min(255, PB + 45)));
  end;

  { koin (bergoyang pelan) }
  if not CoinTaken then
  begin
    CX := Round(CoinRect.x + 12);
    CY := Round(CoinRect.y + 12 + Sin(Tick / 8) * 3);
    FillCircle(CX, CY, 13, 200, 140, 10);
    FillCircle(CX, CY, 11, 255, 205, 40);
    FillCircle(CX, CY, 7, 255, 235, 110);
    FillBox(CX - 1, CY - 5, 3, 10, 210, 150, 20);
  end;

  { bos dan bar HP }
  if BossActive then
  begin
    DrawBossSprite(BossX, BossY, PlayerX);

    Ratio := BossHP / BOSS_MAX_HP;
    if Ratio > 0.6 then
    begin BR := 70; BG := 210; BB := 90; end
    else if Ratio > 0.3 then
    begin BR := 250; BG := 200; BB := 40; end
    else
    begin BR := 240; BG := 60; BB := 60; end;

    DrawTextEx(Font, 'BOS  HP ' + IntToStr(BossHP) + '/' + IntToStr(BOSS_MAX_HP),
      Trunc(BossX + BOSS_W / 2), Trunc(BossY - 66), 255, 255, 255, True, True);
    FillBox(BossX - 11, BossY - 37, 92, 14, 15, 15, 30);
    FillBox(BossX - 9, BossY - 35, 88, 10, 70, 30, 40);
    FillBox(BossX - 9, BossY - 35, 88 * BossHP / BOSS_MAX_HP, 10, BR, BG, BB);
  end;

  { anak bos }
  for I := 1 to MAX_MINIONS do
    if Minions[I].Active then
      DrawMinionSprite(Minions[I].X, Minions[I].Y);

  { pemain (berkedip saat kebal) }
  if not ((PlayerInvuln > 0) and ((PlayerInvuln div 4) mod 2 = 0)) then
    DrawPlayerSprite(PlayerX, PlayerY, PlayerFacing);

  { peluru pemain }
  for I := 1 to MAX_BULLETS do
    if Bullets[I].Active then
    begin
      FillBox(Bullets[I].X - 1, Bullets[I].Y - 1, BULLET_SIZE + 2, 6, 255, 160, 30);
      FillBox(Bullets[I].X, Bullets[I].Y, BULLET_SIZE, 4, 255, 240, 140);
    end;

  { peluru bos }
  for I := 1 to MAX_ENEMY_BULLETS do
    if EnemyBullets[I].Active then
    begin
      CX := Round(EnemyBullets[I].X + ENEMY_BULLET_SIZE / 2);
      CY := Round(EnemyBullets[I].Y + ENEMY_BULLET_SIZE / 2);
      FillCircle(CX, CY, 8, 150, 20, 30);
      FillCircle(CX, CY, 6, 255, 70, 70);
      FillCircle(CX, CY, 3, 255, 200, 200);
    end;

  { ---- HUD atas ---- }
  DrawPanel(8, 8, SCREEN_W - 16, 78, 15, 25, 55, 28, 45, 95);

  DrawTextEx(MidFont, 'EDUQUEST', 28, 12, 255, 225, 80, False, True);
  DrawTextEx(Font, 'Level ' + IntToStr(Level) + ' / ' + IntToStr(TotalLevels),
    28, 50, 200, 220, 255, False, True);

  FillBox(232, 20, 2, 52, 60, 80, 130);
  DrawTextEx(Font, 'Skor: ' + IntToStr(Score), 250, 16, 255, 255, 255, False, True);
  DrawTextEx(Font, 'Benar: ' + IntToStr(CorrectInLevel) + ' / ' + IntToStr(LevelQCount(Level)),
    250, 50, 150, 235, 165, False, True);

  FillBox(452, 20, 2, 52, 60, 80, 130);
  DrawTextEx(Font, 'Nyawa', 470, 16, 255, 150, 160, False, True);
  for I := 1 to PLAYER_MAX_LIVES do
    DrawHeart(470 + (I - 1) * 30, 48, I <= PlayerLives);

  FillBox(660, 20, 2, 52, 60, 80, 130);
  DrawTextEx(Font, 'Senjata Lv ' + IntToStr(WeaponLevel) + ' / ' + IntToStr(MAX_WEAPON),
    680, 16, 255, 215, 90, False, True);
  for I := 1 to MAX_WEAPON do
    if I <= WeaponLevel then
      FillRound(680 + (I - 1) * 44, 50, 38, 14, 255, 210, 60)
    else
      FillRound(680 + (I - 1) * 44, 50, 38, 14, 60, 75, 115);

  { ---- petunjuk bawah ---- }
  DrawTextEx(Font, 'Kalahkan bos dan anak buahnya, lalu jawab kuis untuk upgrade senjata!',
    20, 527, 255, 240, 170, False, True);
  DrawTextEx(Font, 'Gerak: A/D atau panah | Lompat: SPACE | Tembak: J | Pause: P | Musik: M | Keluar: ESC',
    20, 560, 255, 255, 255, False, True);
end;

procedure DrawQuiz;
var
  I, Y: Integer;
  Txt: string;
  Letters: string;
begin
  DimScreen(150);
  DrawPanel(130, 95, 700, 400, 20, 30, 70, 245, 248, 255);
  FillBox(137, 102, 686, 50, 60, 100, 220);
  DrawTextEx(Font, 'KUIS EDUKASI - Bos dikalahkan!', 480, 115, 255, 255, 255, True, True);

  DrawTextEx(MidFont, Questions[QuestionIndex].Text, 480, 170, 25, 35, 70, True, False);

  Letters := 'ABC';
  for I := 0 to 2 do
  begin
    Y := 225 + I * 70;
    case I of
      0: Txt := Questions[QuestionIndex].A;
      1: Txt := Questions[QuestionIndex].B;
    else
      Txt := Questions[QuestionIndex].C;
    end;
    FillRound(170, Y, 620, 56, 150, 165, 210);
    FillRound(172, Y + 2, 616, 52, 232, 238, 252);
    FillCircle(206, Y + 28, 19, 60, 100, 220);
    FillCircle(206, Y + 28, 16, 90, 135, 245);
    DrawTextEx(Font, Letters[I + 1], 206, Y + 16, 255, 255, 255, True, False);
    DrawTextEx(MidFont, OptText(Txt), 240, Y + 10, 25, 35, 70, False, False);
  end;

  DrawTextEx(Font, 'Tekan tombol A, B, atau C untuk menjawab', 480, 440, 120, 65, 25, True, False);
end;

{ Menu awal: tombol Play dan Keluar }
procedure DrawMenu;
var
  Bob: Integer;
begin
  Bob := Round(Sin(Tick / 18) * 5);
  DrawBackground;

  { karakter hiasan di kiri dan kanan }
  DrawPlayerSprite(150, GROUND_Y - PLAYER_H, 1);
  DrawBossSprite(745, GROUND_Y - BOSS_H, 0);

  DrawPanel(250, 110, 460, 350, 255, 210, 60, 28, 42, 90);
  DrawTextEx(BigFont, 'EDUQUEST', 480, 128 + Bob, 255, 225, 90, True, True);
  DrawTextEx(Font, 'Petualangan Pintar', 480, 200, 190, 210, 255, True, False);

  { Tombol Play }
  if MenuSel = 0 then
  begin
    FillRound(350, 270, 260, 50, 255, 255, 255);
    FillRound(353, 273, 254, 44, 255, 210, 60);
    DrawArrow(322, 295);
    DrawTextEx(MidFont, 'PLAY', 480, 278, 40, 30, 10, True, False);
  end
  else
  begin
    FillRound(350, 270, 260, 50, 20, 30, 60);
    FillRound(353, 273, 254, 44, 70, 95, 160);
    DrawTextEx(MidFont, 'PLAY', 480, 278, 255, 255, 255, True, False);
  end;

  { Tombol Keluar }
  if MenuSel = 1 then
  begin
    FillRound(350, 340, 260, 50, 255, 255, 255);
    FillRound(353, 343, 254, 44, 255, 210, 60);
    DrawArrow(322, 365);
    DrawTextEx(MidFont, 'KELUAR', 480, 348, 40, 30, 10, True, False);
  end
  else
  begin
    FillRound(350, 340, 260, 50, 20, 30, 60);
    FillRound(353, 343, 254, 44, 70, 95, 160);
    DrawTextEx(MidFont, 'KELUAR', 480, 348, 255, 255, 255, True, False);
  end;

  DrawTextEx(Font, 'Klik tombol, atau Panah Atas/Bawah + ENTER', 480, 410, 170, 190, 235, True, False);
  DrawTextEx(Font, 'Saat bermain, tekan P untuk pause', 480, 433, 140, 160, 210, True, False);
end;

{ Tampilan saat game di-pause }
procedure DrawPause;
begin
  DimScreen(150);
  DrawPanel(240, 150, 480, 300, 255, 210, 60, 28, 42, 90);
  DrawTextEx(BigFont, 'PAUSE', 480, 172, 255, 225, 90, True, True);
  DrawTextEx(MidFont, 'P / ENTER  =  Lanjutkan', 480, 265, 255, 255, 255, True, False);
  DrawTextEx(MidFont, 'Q  =  Menu Utama', 480, 315, 255, 255, 255, True, False);
  DrawTextEx(MidFont, 'ESC  =  Keluar', 480, 365, 255, 255, 255, True, False);
end;

{ Layar menang }
procedure DrawWinScreen;
begin
  DimScreen(160);
  DrawPanel(130, 140, 700, 300, 255, 210, 60, 28, 60, 70);
  DrawTextEx(BigFont, 'HEBAT!', 480, 165, 255, 230, 90, True, True);
  DrawTextEx(MidFont, IntToStr(QuestionCount) + ' kuis selesai!', 480, 245, 255, 255, 255, True, False);
  DrawTextEx(MidFont, 'Skor akhir: ' + IntToStr(Score), 480, 290, 120, 255, 160, True, False);
  DrawTextEx(Font, 'Tekan ENTER untuk bermain lagi atau ESC untuk keluar', 480, 370, 200, 220, 255, True, False);
end;

{ Layar kalah }
procedure DrawGameOverScreen;
begin
  DimScreen(170);
  DrawPanel(130, 140, 700, 300, 230, 60, 70, 45, 25, 50);
  DrawTextEx(BigFont, 'GAME OVER!', 480, 165, 255, 90, 90, True, True);
  DrawTextEx(MidFont, 'Nyawamu sudah habis.', 480, 245, 255, 255, 255, True, False);
  DrawTextEx(MidFont, 'Skor akhir: ' + IntToStr(Score), 480, 290, 255, 230, 90, True, False);
  DrawTextEx(Font, 'Tekan ENTER untuk bermain lagi', 480, 370, 200, 220, 255, True, False);
end;

{ Cek apakah titik (PX, PY) berada di dalam kotak tombol }
function PointInBox(PX, PY, X, Y, W, H: Single): Boolean;
begin
  Result := (PX >= X) and (PX <= X + W) and (PY >= Y) and (PY <= Y + H);
end;

procedure AnswerQuiz(Choice: Integer);
var
  Msg: string;
begin
  QuizOpen := False;
  Inc(AnsweredInLevel);

  if Choice = Questions[QuestionIndex].Correct then
  begin
    { Benar: poin + skor tambahan + upgrade senjata }
    Inc(Score, 10 + BONUS_SCORE);
    Inc(CorrectInLevel);
    PlaySfx(3);

    if WeaponLevel < MAX_WEAPON then
    begin
      Inc(WeaponLevel);
      Msg := 'EduQuest - Benar! Senjata naik ke Lv ' + IntToStr(WeaponLevel);
    end
    else
      Msg := 'EduQuest - Benar! Senjata sudah maksimal';
  end
  else
  begin
    { Salah: lanjut ke bos berikutnya, tanpa upgrade senjata }
    if Score >= 5 then Dec(Score, 5);
    PlaySfx(4);
    Msg := 'EduQuest - Jawaban salah, tidak ada upgrade senjata';
  end;

  if AnsweredInLevel >= LevelQCount(Level) then
  begin
    AnsweredInLevel := 0;
    CorrectInLevel := 0;
    if Level < TotalLevels then
    begin
      Inc(Level);
      SetupLevel;
      ResetPlayer;
      SDL_SetWindowTitle(Window, 'EduQuest - Level baru terbuka!');
    end
    else
    begin
      GameWon := True;
      SDL_SetWindowTitle(Window, PChar('EduQuest - Selamat! Semua ' + IntToStr(QuestionCount) + ' kuis selesai!'));
    end;
  end
  else
  begin
    { Bos baru muncul untuk soal berikutnya }
    SetupLevel;
    ResetPlayer;
    SDL_SetWindowTitle(Window, PChar(Msg));
  end;
end;

procedure UpdatePlayer;
var
  I: Integer;
  OnGround: Boolean;
  OldBottom, NewBottom: Single;
  begin
  KeyState := SDL_GetKeyboardState(@KeyCount);

  if KeyState[SDL_SCANCODE_RIGHT] or KeyState[SDL_SCANCODE_D] then
  begin
    PlayerX := PlayerX + 4;
    PlayerFacing := 1;
  end;

  if KeyState[SDL_SCANCODE_LEFT] or KeyState[SDL_SCANCODE_A] then
begin
  PlayerX := PlayerX - 4;
  PlayerFacing := -1;
end;

  if PlayerX < 0 then PlayerX := 0;
  if PlayerX > SCREEN_W - PLAYER_W then PlayerX := SCREEN_W - PLAYER_W;

  OldBottom := PlayerY + PLAYER_H;
  VelocityY := VelocityY + GRAVITY;
  PlayerY := PlayerY + VelocityY;
  NewBottom := PlayerY + PLAYER_H;
  OnGround := False;

  { Tanah }
  if NewBottom >= GROUND_Y then
  begin
    PlayerY := GROUND_Y - PLAYER_H;
    VelocityY := 0;
    OnGround := True;
  end
  else if VelocityY >= 0 then
    { Platform (bisa dilompati dari bawah, mendarat dari atas) }
    for I := 1 to PlatCount do
      if (PlayerX + PLAYER_W > Plats[I].X) and (PlayerX < Plats[I].X + Plats[I].W) and
         (OldBottom <= Plats[I].Y) and (NewBottom >= Plats[I].Y) then
      begin
        PlayerY := Plats[I].Y - PLAYER_H;
        VelocityY := 0;
        OnGround := True;
        Break;
      end;

  Jumping := not OnGround;

  { Koin }
  if (not CoinTaken) and
     (PlayerX < CoinRect.x + CoinRect.w) and (PlayerX + PLAYER_W > CoinRect.x) and
     (PlayerY < CoinRect.y + CoinRect.h) and (PlayerY + PLAYER_H > CoinRect.y) then
  begin
    CoinTaken := True;
    Inc(Score, 5);
    PlaySfx(2);
  end;

  { Kuis terbuka otomatis saat bos kalah (lihat UpdateBullets), tanpa gerbang }
 end;

begin
  Running := True;
  KeyCount := 0;
  InitQuestions;

  if not SDL_Init(SDL_INIT_VIDEO or SDL_INIT_AUDIO) then
  begin
    WriteLn('SDL gagal dimulai: ', SDL_GetError);
    Halt(1);
  end;
  if not SDL_CreateWindowAndRenderer('EduQuest - Petualangan Pintar', SCREEN_W, SCREEN_H, 0, @Window, @Renderer) then
  begin
    WriteLn('Gagal membuat window: ', SDL_GetError);
    SDL_Quit;
    Halt(1);
  end;

  if not TTF_Init then
    WriteLn('Peringatan: SDL_ttf tidak tersedia; teks mungkin tidak tampil.')
  else
  begin
    FontPath := 'C:\Windows\Fonts\arial.ttf';
    if not FileExists(FontPath) then
      FontPath := '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';
    Font := TTF_OpenFont(PChar(FontPath), 20);
    BigFont := TTF_OpenFont(PChar(FontPath), 48);
    MidFont := TTF_OpenFont(PChar(FontPath), 28);
    if Font = nil then WriteLn('Font tidak ditemukan. Atur FontPath di source code.');
  end;

  InitAudio;
  NewGame;
  InMenu := True;   { game dimulai dari menu awal }
  MenuSel := 0;

  while Running do
  begin
    while SDL_PollEvent(@Event) do
    begin
      case Event.type_ of
        SDL_EVENT_QUIT: Running := False;
        SDL_EVENT_KEY_DOWN:
          case Event.key.key of
            SDLK_J:
              if (not InMenu) and (not Paused) and (not QuizOpen) and
                 (not GameWon) and (not GameOver) then
                ShootBullet;
            SDLK_ESCAPE: Running := False;
            SDLK_SPACE:
              if (not InMenu) and (not Paused) and (not Jumping) and
                 (not QuizOpen) and (not GameWon) then
              begin
                VelocityY := JUMP_POWER;
                Jumping := True;
                PlaySfx(1);
              end;
            SDLK_M: MusicOn := not MusicOn;

            { Menu awal: pilih Play / Keluar }
            SDLK_UP, SDLK_DOWN:
              if InMenu then MenuSel := 1 - MenuSel;

            { Pause }
            SDLK_P:
              if (not InMenu) and (not QuizOpen) and
                 (not GameWon) and (not GameOver) then
                Paused := not Paused;
            SDLK_Q:
              if Paused then
              begin
                NewGame;
                InMenu := True;
                MenuSel := 0;
              end;

            { Jawab kuis dengan A, B, C }
            SDLK_A: if QuizOpen then AnswerQuiz(1);
            SDLK_B: if QuizOpen then AnswerQuiz(2);
            SDLK_C: if QuizOpen then AnswerQuiz(3);

            SDLK_RETURN:
              if InMenu then
              begin
                if MenuSel = 0 then
                begin
                  NewGame;
                  InMenu := False;
                end
                else
                  Running := False;
              end
              else if Paused then
                Paused := False
              else if GameWon or GameOver then
                NewGame;
          end;

        { Mouse: arahkan kursor untuk menyorot tombol menu }
        SDL_EVENT_MOUSE_MOTION:
          if InMenu then
          begin
            if PointInBox(Event.motion.x, Event.motion.y, 350, 270, 260, 50) then
              MenuSel := 0
            else if PointInBox(Event.motion.x, Event.motion.y, 350, 340, 260, 50) then
              MenuSel := 1;
          end;

        { Mouse: klik kiri pada tombol PLAY atau KELUAR }
        SDL_EVENT_MOUSE_BUTTON_DOWN:
          if InMenu and (Event.button.button = SDL_BUTTON_LEFT) then
          begin
            if PointInBox(Event.button.x, Event.button.y, 350, 270, 260, 50) then
            begin
              NewGame;
              InMenu := False;
            end
            else if PointInBox(Event.button.x, Event.button.y, 350, 340, 260, 50) then
              Running := False;
          end;
      end;
    end;

    if (not InMenu) and (not Paused) and
       (not QuizOpen) and (not GameWon) and (not GameOver) then
    begin
      UpdatePlayer;
      UpdateBullets;
      UpdateBossAttack;
      UpdateMinions;
    end;

    Inc(Tick);
    FeedAudio;

    if InMenu then
      DrawMenu
    else
    begin
      DrawWorld;
      if QuizOpen then DrawQuiz;
      if Paused then DrawPause;
      if GameWon then DrawWinScreen;
      if GameOver then DrawGameOverScreen;
    end;

    SDL_RenderPresent(Renderer);
    SDL_Delay(16);
  end;

  if AudioStream <> nil then SDL_DestroyAudioStream(AudioStream);
  if Font <> nil then TTF_CloseFont(Font);
  if BigFont <> nil then TTF_CloseFont(BigFont);
  if MidFont <> nil then TTF_CloseFont(MidFont);
  TTF_Quit;
  SDL_DestroyRenderer(Renderer);
  SDL_DestroyWindow(Window);
  SDL_Quit;
end.