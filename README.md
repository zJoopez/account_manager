# Account Manager

A Toribash script that keeps a list of your accounts. Click one to log in. The game then keeps that
account, also on other servers and after a restart.

Built for Toribash 5.76 and up.

## Install

1. Download `account_manager.zip` and unzip it into Toribash's `data/script` folder. You get
   `data/script/account_manager/account_manager.lua`.
2. In game, type `/ls account_manager/account_manager.lua` in chat.

Another folder name works too (`/ls <folder>/account_manager.lua`), also one folder deeper. To move it to
another Toribash install, copy the whole folder: your saved list comes along.

## Use

- **Add account** saves a name and password. Click a row to log in as that account.
- In a room you're moved to spectators first, as the server only switches accounts for spectators.
- In single player the free play game restarts.
- The row buttons edit or remove an account. Edit leaves the password empty: leave it empty to keep it.

## Master password (optional)

**Master password** encrypts the whole list, names too. The script then asks for it each time it's
loaded. Unlocking takes about a second, which slows down anyone guessing passwords on a copied file.
If you forget it, the list can't be recovered: **Forgot it** starts a new one.

## Safety

- Your list is saved in `accounts.dat` in the script's folder. **Never share that file.** To share the
  script, share the folder without it. Without a master password, its passwords are only scrambled.
- Other scripts can't read the saved passwords from this one. A script that's already running could
  still catch a password while you type it or while it's sent to the game, so only run scripts you
  trust.

## Tests

From the `account_manager` folder inside `data/script`, with Lua 5.1:

```
lua5.1 tests/run.lua [another install's data/script folder]
```

They check the encryption against known answers and click through the window on the game's own UI
code, with a stand-in game and server. They never read your `accounts.dat`.
