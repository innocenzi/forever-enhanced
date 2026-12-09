-- Adverts: the words and phrases that make a message one, written by hand, in English and in French whatever the client's language (players of
-- both share a realm). Lower case, without accents (messages are folded before
-- they're compared); each matches as whole words only ("vend" isn't found in
-- "vendredi"). Kept short: a word people also use to talk hides conversations.

local _, ns = ...

local Spam = ns:GetFeature("chat", "spam")

Spam.ADVERT_WORDS = {
    -- English
    "wts",
    "wtb",
    "wtt",
    "lfw",
    "selling",
    "buying",
    "for sale",
    "cheaper than",
    "your mats",
    "boost",
    "boosts",
    "boosting",
    "tips are appreciated",
    "is recruiting",
    -- French
    "vends",
    "vend",
    "achete",
    "a vendre",
    "cherche travail",
    "moins cher",
    "vos compos",
}
