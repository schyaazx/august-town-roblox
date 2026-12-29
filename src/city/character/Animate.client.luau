-- สคริปต์ชื่อ "Animate" ใน StarterCharacterScripts
-- แทนที่สคริปต์เดิน/กระโดดชูแขนมาตรฐานของ Roblox เพื่อให้ระบบ FiveM Full-Body Animator (Poses.luau) คุมทั้งตัว 100%

local char = script.Parent
local hum = char and char:WaitForChild("Humanoid", 5) :: Humanoid?
local animator = hum and hum:FindFirstChildOfClass("Animator")
if animator then
	for _, track in animator:GetPlayingAnimationTracks() do
		track:Stop(0)
	end
end
