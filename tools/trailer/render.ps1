# Echo Loop launch trailer: one-command re-render.
#   powershell -ExecutionPolicy Bypass -File tools\trailer\render.ps1            # everything
#   powershell -ExecutionPolicy Bypass -File tools\trailer\render.ps1 -SkipVideo # music + encode only
# 1. Movie Maker renders the bot-driven picture frame-exact at 1920x1080/60 (takes ~15-20 min;
#    the window runs slower than real time while it renders, the file is exactly 60 fps).
# 2. tools/audio/trailer_score.py renders the score on recorded CC0 samples; music.gd lays the game's
#    sounds on top (48 kHz stereo) and writes the beat grid and the .srt.
# 3. ffmpeg trims the warm-up frames, lays the score under the picture and encodes the deliverables.
# The user's save is never touched (--no-save; the trailer also turns persistence off).
param([switch]$SkipVideo, [switch]$SkipMusic)
# Native tools write warnings to stderr; PowerShell 5.1 would treat those as errors under "Stop",
# so failures are detected from exit codes and output files instead.
$ErrorActionPreference = "Continue"

$Root   = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$Bin    = "C:\Users\User\AppData\Local\Microsoft\WinGet\Links"
$Godot  = Join-Path $Bin "godot_console.exe"
$Ffmpeg = Join-Path $Bin "ffmpeg.exe"
$Ffprobe = Join-Path $Bin "ffprobe.exe"
$Out    = Join-Path $Root "packaging\trailer"
$Work   = Join-Path $Out "work"
$Avi    = Join-Path $Work "trailer.avi"
$Wav    = Join-Path $Work "score.wav"
New-Item -ItemType Directory -Force $Work | Out-Null

# The film's length comes from the cue sheet: 164 beats at 112.5 BPM = 5248 frames at 60 fps.
$Total = 5248

if (-not $SkipVideo) {
    # Movie Maker takes the movie size from the window at start; the project overrides the window to
    # 1600x900, so a temporary override.cfg asks for 1080p (and best MJPEG quality). Always removed.
    $Override = Join-Path $Root "override.cfg"
    @"
[display]
window/size/window_width_override=1920
window/size/window_height_override=1080

[editor]
movie_writer/mjpeg_quality=0.95
"@ | Set-Content -Encoding ascii $Override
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

# MJPEG from Movie Maker is full range: convert to limited-range BT.709 for players and the Store.
$Trim = "trim=start_frame=$($Offset):end_frame=$($End),setpts=PTS-STARTPTS"
$Color = "scale=in_range=full:out_range=tv:out_color_matrix=bt709:flags=lanczos+accurate_rnd,format=yuv420p"
$Tags = @("-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-color_range", "tv")

$Mp4_60 = Join-Path $Out "EchoLoop_Trailer_1080p60.mp4"
$Mp4_30 = Join-Path $Out "EchoLoop_Trailer_1080p30.mp4"
$Teaser = Join-Path $Out "EchoLoop_Teaser_720p.webm"

Write-Host "Encoding 1080p60..."
& $Ffmpeg -y -v error -stats -i $Avi -i $Wav -filter_complex "[0:v]$Trim,$Color[v]" -map "[v]" -map 1:a `
    -c:v libx264 -profile:v high -level 4.2 -preset slow -crf 18 -g 60 -bf 2 -r 60 @Tags `
    -c:a aac -b:a 320k -ar 48000 -ac 2 -t ($Total / 60.0) -movflags +faststart $Mp4_60

Write-Host "Encoding 1080p30..."
& $Ffmpeg -y -v error -stats -i $Avi -i $Wav -filter_complex "[0:v]$Trim,fps=30,$Color[v]" -map "[v]" -map 1:a `
    -c:v libx264 -profile:v high -level 4.1 -preset slow -crf 18 -g 30 -bf 2 -r 30 @Tags `
    -c:a aac -b:a 320k -ar 48000 -ac 2 -t ($Total / 60.0) -movflags +faststart $Mp4_30

# Teaser: the escape drop, "RUN." to "ESCAPED" (beats 108-125, 9.07 s), 720p VP9 + Opus.
$T0 = 108 * 60.0 / 112.5
$TD = 17 * 60.0 / 112.5
Write-Host "Encoding teaser..."
& $Ffmpeg -y -v error -stats -ss $T0 -t $TD -i $Mp4_60 `
    -vf "scale=1280:720:flags=lanczos,fade=t=out:st=$($TD - 0.4):d=0.4" `
    -af "afade=t=in:d=0.02,afade=t=out:st=$($TD - 0.6):d=0.6" `
    -c:v libvpx-vp9 -b:v 0 -crf 30 -row-mt 1 -deadline good -cpu-used 2 -c:a libopus -b:a 160k $Teaser

# README GIF (~9 s, 800 px, loops): RUN. + chase (beats 108-120), ESCAPED (120-122), the 4-crew wheel (136-139.5).
$Gif = Join-Path $Out "EchoLoop_Teaser.gif"
$B = 60.0 / 112.5
$Seg = "[0:v]trim=$(108*$B):$(120*$B),setpts=PTS-STARTPTS[s1];[0:v]trim=$(120*$B):$(122*$B),setpts=PTS-STARTPTS[s2];" +
       "[0:v]trim=$(136.15*$B):$(139.6*$B),setpts=PTS-STARTPTS[s3];[s1][s2][s3]concat=n=3:v=1:a=0," +
       "fps=10,scale=800:-1:flags=lanczos,split[g1][g2];[g1]palettegen=max_colors=96:stats_mode=diff[p];" +
       "[g2][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle"
Write-Host "Encoding README GIF..."
& $Ffmpeg -y -v error -i $Mp4_60 -filter_complex $Seg -loop 0 $Gif

# README thumbnail: a striking frame (the 4-crew wheel) with a play button.
$Thumb = Join-Path $Out "EchoLoop_Trailer_thumb.jpg"
$ThumbT = 138.6 * $B
$Tri = "lte(abs(Y-360),(700-X)*50/90)*gte(X,612)*lte(X,700)"
$Ring = "gte(hypot(X-640,Y-360),92)*lte(hypot(X-640,Y-360),100)"
$Disk = "lt(hypot(X-640,Y-360),92)"
$Btn = "color=c=black@0:s=1280x720,format=rgba,geq=r='255*($Tri+$Ring)':g='255*($Tri+$Ring)':b='255*($Tri+$Ring)':a='if($Tri+$Ring,255,if($Disk,130,0))'"
Write-Host "Making thumbnail..."
& $Ffmpeg -y -v error -ss $ThumbT -i $Mp4_60 -f lavfi -i $Btn -filter_complex "[0:v]scale=1280:720:flags=lanczos[b];[b][1:v]overlay=0:0" -frames:v 1 -q:v 2 $Thumb

foreach ($f in @($Mp4_60, $Mp4_30, $Teaser, $Gif, $Thumb, (Join-Path $Out "EchoLoop_Trailer.srt"))) {
    if (Test-Path $f) { "{0,-40} {1,8:N1} MB" -f (Split-Path $f -Leaf), ((Get-Item $f).Length / 1MB) }
}
