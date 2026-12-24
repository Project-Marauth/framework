--- Prints the open preview's bone positions in pose-local space, for calibrating a new pose.
concommand.Add("marauth_posing_bones", function()
    marauth.posing:PrintGhostBones()
end)
