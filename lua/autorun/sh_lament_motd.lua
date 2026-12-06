-- LAMENT: message of the day shown in the middle of the Q menu.
-- Set it from the server console / server.cfg:   lament_motd "your message here"
-- Leave it empty to show a rotating daily tip instead.
CreateConVar("lament_motd", "", { FCVAR_ARCHIVE, FCVAR_REPLICATED }, "Message of the day shown in the middle of the Q menu (empty = daily tip)")
