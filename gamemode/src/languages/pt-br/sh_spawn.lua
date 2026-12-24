if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["spawn.title"] = "Escolha o ponto de surgimento",
    ["spawn.zone.count.one"] = "{1} posição",
    ["spawn.zone.count.other"] = "{1} posições",
    ["spawn.noZones.faction"] = "Sua facção não tem zonas de surgimento em {1}.",
    ["spawn.command.noPermission"] = "[marauth.spawn] Você não tem permissão para executar este comando.",
    ["spawn.command.targetMissing"] = "[marauth.spawn] jogador alvo não encontrado.",
    ["spawn.command.noZones"] = "[marauth.spawn] {1} não tem zonas de surgimento em {2}.",
    ["spawn.refuse.expired"] = "Sua seleção de surgimento expirou.",
    ["spawn.refuse.noLongerCurrent"] = "Essa seleção de surgimento não está mais válida.",
    ["spawn.refuse.malformed"] = "Seleção de surgimento malformada.",
    ["spawn.refuse.notPlaying"] = "Você não está jogando com nenhum personagem.",
    ["spawn.refuse.notAvailable"] = "Esse ponto de surgimento não está disponível para você.",
    ["spawn.refuse.unresolved"] = "Não foi possível determinar esse ponto de surgimento.",
    ["spawn.chosen"] = "Um ponto de surgimento foi escolhido para você.",
})
