if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["settings.title"] = "Ustawienia",
    ["settings.description"] = "Dostosuj sterowanie, dźwięk i preferencje interfejsu.",
    ["settings.hint.keybind"] = "Kliknij, a potem naciśnij klawisz, przycisk myszy lub obróć kółko, aby go przypisać. Prawy przycisk przywraca domyślny.",
    ["settings.hint.listening"] = "Naciśnij klawisz, przycisk myszy lub obróć kółko, aby go przypisać. Escape lub kliknięcie gdzie indziej anuluje.",
    ["settings.hint.slider"] = "Przeciągnij, aby wyregulować. Kliknij liczbę, aby wpisać dokładną wartość.",
    ["settings.hint.search"] = "Dopasowuje nazwy ustawień, kategorie i opisy; każde słowo musi się pojawić. Escape czyści wyszukiwanie.",
    ["settings.count.one"] = "{1} ustawienie",
    ["settings.count.other"] = "{1} ustawień",
    ["settings.count.few"] = "{1} ustawienia",
    ["settings.count.many"] = "{1} ustawień",
    ["settings.search"] = "Szukaj",
    ["settings.search.placeholder"] = "Szukaj w ustawieniach",
    ["settings.search.clear"] = "Wyczyść",
    ["settings.search.clear.tip"] = "Wyczyść wyszukiwanie",
    ["settings.search.results"] = "Wyniki",
    ["settings.search.showing"] = "Pokazano {1} z {2}.",
    ["settings.search.empty.title"] = "Brak pasujących ustawień",
    ["settings.search.empty.body"] = "Nic nie pasuje do tego wyszukiwania. Spróbuj innego słowa albo wyczyść wyszukiwanie.",
    ["settings.empty.title"] = "Brak ustawień",
    ["settings.empty.body"] = "Nie ma tu jeszcze nic do zmiany. Ustawienia pojawią się, gdy framework lub serwer je doda.",
})
