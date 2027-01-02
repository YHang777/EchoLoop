# Echo Loop trailer: one-command re-render. Everything lands in build\trailer\ (git-ignored).
#   powershell -ExecutionPolicy Bypass -File tools\trailer\render.ps1             # everything
#   powershell -ExecutionPolicy Bypass -File tools\trailer\render.ps1 -SkipVideo  # music + encode only
#   powershell -ExecutionPolicy Bypass -File tools\trailer\render.ps1 -SkipMusic  # reuse the score
# 1. The phone pass: the game in its phone layout (compact HUD, on-screen controls) at 1560x720,
#    as a PNG sequence (the main pass draws it inside a plain phone outline).
# 2. Movie Maker renders the bot-driven picture frame-exact at 1920x1080/60 (~20 min; the window
#    runs slower than real time while it renders, the file is exactly 60 fps).
# 3. tools/audio/trailer_score.py renders the score on recorded CC0 samples (fetch them first:
#    python tools/audio/fetch_samples.py, see docs/ASSETS.md); music.gd lays the game's sounds on
#    top (48 kHz stereo) and writes the beat grid, the cut list and the .srt.
# 4. ffmpeg trims the warm-up frames, lays the score under the picture and encodes: the 1080p60
#    and 1080p30 cuts, the 15 s vertical social cut, a README GIF, a thumbnail and a contact sheet.
# The user's save is never touched (--no-save; the trailer also turns persistence off).
param([switch]$SkipVideo, [switch]$SkipMusic, [switch]$SkipPhone)
# Native tools write warnings to stderr; PowerShell 5.1 would treat those as errors under "Stop",
# so failures are detected from exit codes and output files instead.
$ErrorActionPreference = "Continue"

$Root    = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$Bin     = "C:\Users\User\AppData\Local\Microsoft\WinGet\Links"
$Godot   = Join-Path $Bin "godot_console.exe"
$Ffmpeg  = Join-Path $Bin "ffmpeg.exe"
$Ffprobe = Join-Path $Bin "ffprobe.exe"
$Out     = Join-Path $Root "build\trailer"
$Work    = Join-Path $Out "work"
$PhoneDir = Join-Path $Work "phone"
$Avi     = Join-Path $Work "trailer.avi"
$Wav     = Join-Path $Work "score.wav"
New-Item -ItemType Directory -Force $Work | Out-Null
# (Godot must not import the frames and snapshots it writes here)
New-Item -ItemType File -Force (Join-Path $Out ".gdignore") | Out-Null

# The film's length comes from the cue sheet: 164 beats at 112.5 BPM = 5248 frames at 60 fps.
$Total = 5248
$B = 60.0 / 112.5
$Override = Join-Path $Root "override.cfg"

function Write-Override($w, $h) {
    # Movie Maker takes the movie size from the window at start; the project overrides the window,
    # so a temporary override.cfg asks for this size (and best MJPEG quality). Always removed.
    @"
[display]
window/size/window_width_override=$w
window/size/window_height_override=$h

[editor]
movie_writer/mjpeg_quality=0.95
"@ | Set-Content -Encoding ascii $Override
}

if (-not $SkipVideo) {
    if (-not $SkipPhone) {
        Write-Override 1560 720
        try {
            if (Test-Path $PhoneDir) { Remove-Item $PhoneDir -Recurse -Force }
            New-Item -ItemType Directory -Force $PhoneDir | Out-Null
            Write-Host "Rendering the phone pass (1560x720 PNG frames)..."
            & $Godot --path $Root --fixed-fps 60 --resolution 1560x720 --write-movie (Join-Path $PhoneDir "phone.png") `
                --script res://tools/trailer/trailer.gd -- trailer --phone --touch --web-dpr=2 --no-save 2>&1 |
                Out-File -Encoding utf8 (Join-Path $Work "phone.log")
        } finally {
            Remove-Item $Override -Force -ErrorAction SilentlyContinue
        }
        if (-not (Test-Path (Join-Path $Work "phone_offset.txt"))) { throw "phone pass wrote nothing (see work\phone.log)" }
        Remove-Item (Join-Path $PhoneDir "phone.wav") -Force -ErrorAction SilentlyContinue
    }
    Write-Override 1920 1080
    try {
        if (Test-Path $Avi) { Remove-Item $Avi -Force }
        Write-Host "Rendering picture (Movie Maker, $Total frames)..."
        & $Godot --path $Root --fixed-fps 60 --fullscreen --resolution 1920x1080 --write-movie $Avi `
            --script res://tools/trailer/trailer.gd -- trailer --no-save 2>&1 | Out-File -Encoding utf8 (Join-Path $Work "render.log")
    } finally {
        Remove-Item $Override -Force -ErrorAction SilentlyContinue
    }
    if (-not (Test-Path $Avi)) { throw "Movie Maker wrote no AVI (see work\render.log)" }
}

if (-not $SkipMusic) {
    Write-Host "Rendering the score (recorded CC0 instruments) and laying the game sounds..."
    & python (Join-Path $Root "tools\audio\trailer_score.py")
    if ($LASTEXITCODE -ne 0) { throw "trailer_score.py failed (are the samples fetched? see docs/ASSETS.md)" }
    & $Godot --headless --path $Root --script res://tools/trailer/music.gd -- --no-save 2>&1 | Out-File -Encoding utf8 (Join-Path $Work "music.log")
    if (-not (Test-Path $Wav)) { throw "music.gd wrote no WAV (see work\music.log)" }
    Get-Content (Join-Path $Work "music_report.txt")
}

# Warm-up frames at the head of the AVI (shader compiles) are trimmed off.
$Offset = [int](Get-Content (Join-Path $Work "trailer_offset.txt"))
$Count = [int](& $Ffprobe -v error -select_streams v:0 -count_packets -show_entries stream=nb_read_packets -of csv=p=0 $Avi)
Write-Host "AVI frames: $Count (warm-up $Offset + film $Total + tail $($Count - $Offset - $Total))"
if ($Count -lt $Offset + $Total) { throw "AVI is short: $Count frames" }
$End = $Offset + $Total

# MJPEG from Movie Maker is full range: convert to limited-range BT.709 for players.
$Trim = "trim=start_frame=$($Offset):end_frame=$($End),setpts=PTS-STARTPTS"
$Color = "scale=in_range=full:out_range=tv:out_color_matrix=bt709:flags=lanczos+accurate_rnd,format=yuv420p"
$Tags = @("-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-color_range", "tv")

$Mp4_60 = Join-Path $Out "EchoLoop_Trailer_1080p60.mp4"
$Mp4_30 = Join-Path $Out "EchoLoop_Trailer_1080p30.mp4"
$Web    = Join-Path $Out "EchoLoop_Trailer_720p_web.mp4"
$Vert   = Join-Path $Out "EchoLoop_Social_15s_1080x1920.mp4"
$Gif    = Join-Path $Out "EchoLoop_Teaser.gif"
$Thumb  = Join-Path $Out "EchoLoop_Trailer_thumb.jpg"
$Sheet  = Join-Path $Out "EchoLoop_Trailer_contact_sheet.png"

Write-Host "Encoding 1080p60..."
& $Ffmpeg -y -v error -stats -i $Avi -i $Wav -filter_complex "[0:v]$Trim,$Color[v]" -map "[v]" -map 1:a `
    -c:v libx264 -profile:v high -level 4.2 -preset slow -crf 18 -g 60 -bf 2 -r 60 @Tags `
    -c:a aac -b:a 320k -ar 48000 -ac 2 -t ($Total / 60.0) -movflags +faststart $Mp4_60

Write-Host "Encoding 1080p30..."
& $Ffmpeg -y -v error -stats -i $Avi -i $Wav -filter_complex "[0:v]$Trim,fps=30,$Color[v]" -map "[v]" -map 1:a `
    -c:v libx264 -profile:v high -level 4.1 -preset slow -crf 21 -g 30 -bf 2 -r 30 @Tags `
    -c:a aac -b:a 192k -ar 48000 -ac 2 -t ($Total / 60.0) -movflags +faststart $Mp4_30

Write-Host "Encoding the small 720p copy (docs/media, linked from the README)..."
& $Ffmpeg -y -v error -stats -i $Mp4_60 -vf "fps=30,scale=1280:720:flags=lanczos" -c:v libx264 -profile:v high -preset slow `
    -crf 25 -g 60 @Tags -c:a aac -b:a 160k -movflags +faststart $Web

# The 15 s vertical cut: one stretch of the film with its own music, beats 108-136 (14.93 s):
# RUN., the chase, ESCAPED, the win card, the Daily Job and the hideout lobby. The 16:9 picture
# sits in the middle over a blurred, zoomed copy of itself; the name on top, the call to action
# under it.
$V0 = 108 * $B
$VD = 28 * $B
$Font = "C\:/Windows/Fonts/bahnschrift.ttf"
$VF = "[0:v]split[a][b];[a]scale=-2:1920,crop=1080:1920,gblur=sigma=28,eq=brightness=-0.18:saturation=0.8[bg];" +
      "[b]scale=1080:-2:flags=lanczos[fg];[bg][fg]overlay=0:(H-h)/2-60," +
      "drawtext=fontfile='$Font':text='ECHO LOOP':fontsize=120:fontcolor=white:x=(w-tw)/2:y=250," +
      "drawtext=fontfile='$Font':text='A co-op time-loop heist':fontsize=46:fontcolor=0xD8DEE8:x=(w-tw)/2:y=395," +
      "drawtext=fontfile='$Font':text='Play free in your browser':fontsize=64:fontcolor=white:x=(w-tw)/2:y=1450," +
      "drawtext=fontfile='$Font':text='yhang777.github.io/TakeItBack':fontsize=50:fontcolor=0xF5BD52:x=(w-tw)/2:y=1550," +
      "fade=t=in:st=0:d=0.25,fade=t=out:st=$($VD - 0.5):d=0.5,format=yuv420p[v]"
Write-Host "Encoding the 15 s vertical cut..."
& $Ffmpeg -y -v error -stats -ss $V0 -t $VD -i $Mp4_60 -filter_complex $VF -map "[v]" -map 0:a `
    -af "afade=t=in:d=0.05,afade=t=out:st=$($VD - 0.8):d=0.8" `
    -c:v libx264 -profile:v high -preset slow -crf 20 -r 30 -c:a aac -b:a 192k -movflags +faststart $Vert

# README GIF (~9 s, 640 px, loops): the guard pup, the chase, ESCAPED, the hideout lobby.
$Seg = "[0:v]trim=$(72.5*$B):$(75.5*$B),setpts=PTS-STARTPTS[s1];[0:v]trim=$(113*$B):$(122*$B),setpts=PTS-STARTPTS[s2];" +
       "[0:v]trim=$(132.6*$B):$(136*$B),setpts=PTS-STARTPTS[s3];[s1][s2][s3]concat=n=3:v=1:a=0," +
       "fps=10,scale=560:-1:flags=lanczos,split[g1][g2];[g1]palettegen=max_colors=80:stats_mode=diff[p];" +
       "[g2][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle"
Write-Host "Encoding README GIF..."
& $Ffmpeg -y -v error -i $Mp4_60 -filter_complex $Seg -loop 0 $Gif

# Thumbnail: the hideout lobby on the countdown, with a play button.
$ThumbT = 135.2 * $B
$Tri = "lte(abs(Y-360),(700-X)*50/90)*gte(X,612)*lte(X,700)"
$Ring = "gte(hypot(X-640,Y-360),92)*lte(hypot(X-640,Y-360),100)"
$Disk = "lt(hypot(X-640,Y-360),92)"
$Btn = "color=c=black@0:s=1280x720,format=rgba,geq=r='255*($Tri+$Ring)':g='255*($Tri+$Ring)':b='255*($Tri+$Ring)':a='if($Tri+$Ring,255,if($Disk,130,0))'"
Write-Host "Making thumbnail..."
& $Ffmpeg -y -v error -ss $ThumbT -i $Mp4_60 -f lavfi -i $Btn -filter_complex "[0:v]scale=1280:720:flags=lanczos[b];[b][1:v]overlay=0:0" -frames:v 1 -q:v 2 $Thumb

# Contact sheet: the middle frame of every shot (cuts.csv from music.gd), 6 across, 320 px each.
$Cuts = @(Import-Csv (Join-Path $Work "cuts.csv") -Header id, b, t, f, tr | Where-Object { $_.b -match '^[0-9.]+$' })
$Picks = @()
for ($i = 0; $i -lt $Cuts.Count; $i++) {
    $b0 = [double]$Cuts[$i].b
    $b1 = if ($i + 1 -lt $Cuts.Count) { [double]$Cuts[$i + 1].b } else { 164.0 }
    $Picks += [int][math]::Round(($b0 + $b1) / 2.0 * 32)
}
$Sel = ($Picks | ForEach-Object { "eq(n\,$_)" }) -join "+"
$Rows = [math]::Ceiling($Picks.Count / 6.0)
Write-Host "Making contact sheet ($($Picks.Count) shots)..."
& $Ffmpeg -y -v error -i $Mp4_60 -vf "select='$Sel',scale=320:180:flags=lanczos,tile=6x$($Rows):padding=4:color=0x101418" -frames:v 1 -fps_mode passthrough $Sheet

foreach ($f in @($Mp4_60, $Mp4_30, $Web, $Vert, $Gif, $Thumb, $Sheet, (Join-Path $Out "EchoLoop_Trailer.srt"))) {
    if (Test-Path $f) { "{0,-42} {1,8:N1} MB" -f (Split-Path $f -Leaf), ((Get-Item $f).Length / 1MB) }
}
