# Cuts a part of a game screenshot and blurs the given boxes (player names) for the documentation.
#   powershell -File blur_names.ps1 <in.jpg> <out.png> "x,y,w,h" ["x,y,w,h;x,y,w,h"]
# Crop is in screenshot pixels; the blur boxes are in pixels of the cut picture. Leave the crop "" for the whole picture.
param([string]$In, [string]$Out, [string]$Crop = "", [string]$Blur = "")
Add-Type -AssemblyName System.Drawing

$attr = New-Object System.Drawing.Imaging.ImageAttributes
$attr.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY) # no see-through edges

function Get-Box([string]$s) {
	$n = $s.Split(",") | ForEach-Object { [int]$_.Trim() }
	return [System.Drawing.Rectangle]::new($n[0], $n[1], $n[2], $n[3])
}

$src = [System.Drawing.Bitmap]::new($In)
$box = if ($Crop) { Get-Box $Crop } else { [System.Drawing.Rectangle]::new(0, 0, $src.Width, $src.Height) }
$img = $src.Clone($box, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$src.Dispose()

$g = [System.Drawing.Graphics]::FromImage($img)
$g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
foreach ($part in ($Blur.Split(";") | Where-Object { $_.Trim() })) {
	$rect = Get-Box $part
	# three passes of shrink-and-grow: letters become a smooth smear, the colours stay
	foreach ($pass in 1..3) {
		$piece = $img.Clone($rect, $img.PixelFormat)
		$sw = [Math]::Max(2, [int]($rect.Width / 22)); $sh = [Math]::Max(2, [int]($rect.Height / 22))
		$small = New-Object System.Drawing.Bitmap $sw, $sh
		$gs = [System.Drawing.Graphics]::FromImage($small)
		$gs.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear
		$gs.DrawImage($piece, [System.Drawing.Rectangle]::new(0, 0, $sw, $sh), 0, 0, $rect.Width, $rect.Height, [System.Drawing.GraphicsUnit]::Pixel, $attr)
		$gs.Dispose()
		$g.DrawImage($small, $rect, 0, 0, $sw, $sh, [System.Drawing.GraphicsUnit]::Pixel, $attr)
		$small.Dispose(); $piece.Dispose()
	}
}
$g.Dispose()
$img.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$img.Dispose()
Write-Output "written $Out"
