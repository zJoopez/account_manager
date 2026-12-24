# Account Manager

A Toribash script that keeps a list of your accounts. Click one to log in. The game then keeps that
account, also on other servers and after a restart.

Built for Toribash 5.76 and up.

## Install

1. Download `account_manager.zip` and extract only the `am` folder in it into Toribash's `data/script`
   folder. You get `data/script/am/am.lua`. If `am` ended up inside an `account_manager` folder, move it up.
2. In game, type `/ls am/am.lua` in chat.

Another folder name works too (`/ls <folder>/am.lua`), also one folder deeper. To move it to
another Toribash install, copy the whole folder: your saved list comes along.

## Use

- **Add account** saves a name and password. Click a row to log in as that account; the check mark
  shows the one you're on.
- In a room you're moved to spectators first, as the server only switches accounts for spectators.
- In single player the free play game restarts.
- The row buttons edit or remove an account. Edit fills in the saved password as stars, **Show** reveals it.
- F1 hides and shows the window. The cross closes the script.

## Master password (optional)

The lock above the list sets one, and is dimmed while there is none. It encrypts the whole list, names
too. The list then starts locked each time the script is loaded, with a field to type the password in.
Click anywhere else to play with the list still locked.

Unlocking takes about a second, which slows down anyone guessing passwords on a copied file. A longer
password (12 characters or more) helps most. If you forget it, the list can't be recovered:
**Forgot it?** starts a new one.

## Safety

- Your list is saved in `accounts.dat` in the script's folder, with a copy in `accounts_backup.dat` in case
  a save is cut off. **Never share those files.** To share the script, share the folder without them.
  Without a master password, the passwords in them are only scrambled.
- With a master password, the list stays encrypted until you unlock it. Only run scripts you trust
  alongside this one.

## Tests

In the repo, not in the zip. From the `am` folder inside `data/script`, with Lua 5.1:

```
lua5.1 tests/run.lua [another install's data/script folder]
```

They check the encryption against known answers and click through the window on the game's own UI
code, with a stand-in game and server. They never read your `accounts.dat`.
