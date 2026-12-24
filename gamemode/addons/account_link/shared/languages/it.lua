if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["accountlink.privilege.name"] = "Ignora i limiti degli account non collegati",
    ["accountlink.privilege.description"] = "Gioca senza i limiti di personaggi e quiz imposti agli account che non hanno collegato Discord sulla piattaforma.",
    ["accountlink.slots.url.one"] = "Il tuo account non è collegato a Discord, quindi puoi avere solo {1} personaggio. Collega Discord su {2} per sbloccare altri slot personaggio.",
    ["accountlink.slots.url.other"] = "Il tuo account non è collegato a Discord, quindi puoi avere solo {1} personaggi. Collega Discord su {2} per sbloccare altri slot personaggio.",
    ["accountlink.slots.site.one"] = "Il tuo account non è collegato a Discord, quindi puoi avere solo {1} personaggio. Collega Discord sul nostro sito per sbloccare altri slot personaggio.",
    ["accountlink.slots.site.other"] = "Il tuo account non è collegato a Discord, quindi puoi avere solo {1} personaggi. Collega Discord sul nostro sito per sbloccare altri slot personaggio.",
    ["accountlink.notice.both.url.one"] = "Il tuo account non è ancora collegato a Discord, quindi puoi avere solo {1} personaggio e devi attendere {2} volte di più per ripetere un quiz non superato. Collega Discord su {3} per rimuovere questi limiti.",
    ["accountlink.notice.both.url.other"] = "Il tuo account non è ancora collegato a Discord, quindi puoi avere solo {1} personaggi e devi attendere {2} volte di più per ripetere un quiz non superato. Collega Discord su {3} per rimuovere questi limiti.",
    ["accountlink.notice.both.site.one"] = "Il tuo account non è ancora collegato a Discord, quindi puoi avere solo {1} personaggio e devi attendere {2} volte di più per ripetere un quiz non superato. Collega Discord sul nostro sito per rimuovere questi limiti.",
    ["accountlink.notice.both.site.other"] = "Il tuo account non è ancora collegato a Discord, quindi puoi avere solo {1} personaggi e devi attendere {2} volte di più per ripetere un quiz non superato. Collega Discord sul nostro sito per rimuovere questi limiti.",
    ["accountlink.notice.slots.url.one"] = "Il tuo account non è ancora collegato a Discord, quindi puoi avere solo {1} personaggio. Collega Discord su {2} per rimuovere questi limiti.",
    ["accountlink.notice.slots.url.other"] = "Il tuo account non è ancora collegato a Discord, quindi puoi avere solo {1} personaggi. Collega Discord su {2} per rimuovere questi limiti.",
    ["accountlink.notice.slots.site.one"] = "Il tuo account non è ancora collegato a Discord, quindi puoi avere solo {1} personaggio. Collega Discord sul nostro sito per rimuovere questi limiti.",
    ["accountlink.notice.slots.site.other"] = "Il tuo account non è ancora collegato a Discord, quindi puoi avere solo {1} personaggi. Collega Discord sul nostro sito per rimuovere questi limiti.",
    ["accountlink.notice.quiz.url"] = "Il tuo account non è ancora collegato a Discord, quindi devi attendere {1} volte di più per ripetere un quiz non superato. Collega Discord su {2} per rimuovere questi limiti.",
    ["accountlink.notice.quiz.site"] = "Il tuo account non è ancora collegato a Discord, quindi devi attendere {1} volte di più per ripetere un quiz non superato. Collega Discord sul nostro sito per rimuovere questi limiti.",
})
