if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["config.intro.line.welcome"] = "Bem-vindo ao framework [b]Marauth[/b].",
    ["config.intro.line.story"] = "Uma nova história começa...",
    ["config.dossier.subject"] = "SUJEITO",
    ["config.dossier.location"] = "LOCAL",
    ["config.dossier.status"] = "SITUAÇÃO",
    ["config.dossier.pending"] = "Pendente",
    ["config.access.not_listed"] = "Bem-vindo, e obrigado pelo seu interesse no servidor!\n\nNo momento estamos em um teste fechado, então apenas testadores convidados podem entrar, e a sua conta ainda não está na lista.\n\nSe quiser participar, você pode se inscrever em nosso site ou perguntar no nosso Discord. É também lá que anunciamos quando o servidor abrir para todos.\n\n{url}\nDiscord: {discord_url}",
    ["config.access.expired"] = "Bem-vindo de volta, e obrigado por nos ajudar a testar!\n\nSeu acesso ao teste expirou em {expiry} (horário do servidor), então você não pode jogar por enquanto. Seus personagens e seu progresso estão guardados e esperando por você.\n\nSe quiser continuar testando, peça a renovação do seu acesso em nosso site ou no nosso Discord.\n\n{url}",
    ["config.access.denied"] = "O acesso da sua conta a este servidor foi negado.\n\nMotivo: {reason}\n\nSe você acredita que isso é um erro, ou quer conversar sobre o assunto, entre em contato com nossa equipe de staff pelo site ou pelo nosso Discord.\n\n{url}",
    ["config.access.not_ready"] = "Obrigado por entrar! O servidor ainda está iniciando e não está totalmente pronto para receber jogadores.\n\nIsso costuma levar menos de um minuto. Aguarde um momento e reconecte.\n\nSe isso continuar acontecendo, avise-nos pelo site ou pelo nosso Discord.\n\n{url}",
    ["config.ban.banned"] = "Você está banido deste servidor até {expiry}. Motivo: {reason} {url}",
    ["config.ban.device"] = "Esta máquina está banida deste servidor. Motivo: {reason} {url}",
    ["config.ban.ip"] = "Seu endereço está banido deste servidor. Motivo: {reason} {url}",
    ["config.moderation.kick"] = "Você foi expulso pela staff. Motivo: {reason}",
    ["config.workshop.kick"] = "Você está sem conteúdo obrigatório do servidor. Assine a coleção da Workshop em %s e reconecte.\nSe você já tiver a coleção, confira se todos os addons estão ativados.",
})
