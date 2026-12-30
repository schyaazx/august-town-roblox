-- สคริปต์ชื่อ "Animate" ใน StarterCharacterScripts
-- แทนที่สคริปต์เดิน/กระโดดมาตรฐานของ Roblox และหยุด AnimationTrack แปลกปลอมที่ไม่ได้มาจากระบบ KeyframeSequence (Poses.luau)

local char = script.Parent
local hum = char and char:WaitForChild("Humanoid", 5) :: Humanoid?
local animator = hum and hum:WaitForChild("Animator", 5) :: Animator?

local function stopIfDefault(track: AnimationTrack)
	local anim = track.Animation
	if anim and anim:GetAttribute("AugustCustomTrack") == true then
		return
	end
	track:Stop(0)
end

if animator then
	for _, track in animator:GetPlayingAnimationTracks() do
		stopIfDefault(track)
	end
	animator.AnimationPlayed:Connect(stopIfDefault)
end
