# Rozbook design proposal (31 December 2026)

One final design for the books hub, the family home and the add screens, before any more code changes. Built from Abdul Hanan's audit (30 December 2026) and a comparison of Khatabook, OkCredit, Vyapar, Money Manager, Wallet, Monefy, Spendee, Splitwise, Easy Khata and Udhaar Book.

The goal: an 80 year old can use it without help.

## Owner's decisions (31 December 2026)
1. Colour rule: gave is red, got is green, everywhere. Agreed.
2. Budget is a limit: Left = Budget minus Spent. Agreed.
3. Bank and wallet accounts: option A, later and off by default. Agreed.

The owner said to build the rest as proposed. What was built is listed under "Built" at the end.

## What the other apps teach us

1. **Two big buttons, one colour rule.** Khatabook, the app most Pakistani shopkeepers already know, has "You Gave" in red and "You Got" in green on every person's page. Splitwise shows money owed to you in green and money you owe in red. A Khatabook redesign study found that the biggest confusion was the same kind of money in different colours on different screens.
2. **Words that work without colour.** "You will get", "You will give". The colour helps, the words carry the meaning.
3. **Home shows one or two numbers, then a list.** No dashboards with many cards.
4. **Budget is a spending limit.** Every budget app shows "spent" against a monthly cap, with a bar.
5. **Fast entry by picture.** Monefy: tap a type picture, type the amount, done.
6. **Paying back part of a loan is just another entry.** No special loan screens.
7. **Older users** need big buttons with words on them, few choices per screen, a clear way back, and feedback after every tap.

Mistakes the others make: colours that change between screens, too many entry types (Income / Expense / Transfer / Loan), bank accounts on the main path, shared books that hide who added what, loans and ads inside the ledger.

Rozbook's opening: no app combines a family budget, udhaar and a small business with Urdu and an easy mode. Khatabook and OkCredit have no Urdu.

## The proposal

### 1. One colour rule everywhere
- Money leaving my hand (spent, I gave) is **red**. Money coming to me (money in, I got) is **green**.
- The totals follow the same rule: "You will get" is green, "You will give" is red.
- This is what build 22 already does, and it matches Khatabook.
- Abdul Hanan suggested the opposite for loans (lending green, borrowing red). I recommend against it: the same action would be red in the house and green with a person, which is the exact confusion the Khatabook study found. **Decided: gave red, got green.**

### 2. Budget is a limit
- Left = Budget − Spent. Money in is shown on its own line and is not added to the budget.
- The bar shows "125% used" and turns amber at 75% and red at 100%.
- "Rs" shows on every amount on the card.
- **Decided: a limit.** Today some families may use the budget as "money given for the house this month". If so, Money in still shows separately so nothing is hidden.

### 3. Family home, top to bottom
1. **Month card**: Budget, Spent, Left, the bar with its percentage, then Money in on its own line.
2. **Two big buttons** in the same order as the card: **Spent** (red) on the left, **Money in** (green) on the right. Words on both buttons, with an icon.
3. **Udhaar card, all time** (its own card, not inside the month): "You will get Rs 1,172" (green), "You will give Rs 1,44,000" (red), and two buttons "I gave money" and "I got money".
4. **This month**: the last 5 entries, grouped by date, each with who added it.
5. **People**: the list, with "Add a person" as a normal button at the top of the list. The floating yellow button goes away, so nothing is covered.

### 4. Two add screens instead of one shared one
**House money** (Spent or Money in):
- Amount with the number pad.
- Type pictures that fit the direction: spending types (Grocery, Milk, Bills, School) for Spent; income types (Salary, Gift, Refund, Other) for Money in.
- Note, date, receipt photo.
- No people chips on this screen.

**Money with a person** (I gave or I got):
- Person first, with the person's current balance shown ("Ahmed owes you Rs 15,000").
- Then amount, note ("What was it for?"), date.
- The switch says **I gave / I got**, not Money out / Money in.
- No House chip, no spending types.
- "Pick the person" shows only after tapping Save with no person picked.

### 5. Books hub
Three kinds of book, each with its own create button and one number on its card:
- **Personal** (only me)
- **Family** (shared, with the budget)
- **Business** (jobs and bills)

Personal and business books already exist; most testers never found them.

### 6. Bank, EasyPaisa and cash
Testers add "Bank" as a person because there is nowhere else to put it. Two options:
- **A. Later, optional (recommended).** Hide accounts by default; turn on "Track bank and wallet balances" in Settings to get a total balance and transfers. Elders never see it.
- **B. Now, for everyone.** Every entry asks which account. More accurate, but one more question on every entry.

**Decided: A, later.** Not built in this round.

### 7. Easy mode for elders
- Text size and button size one step bigger by default in Simple mode.
- Every icon has a word under it.
- After every save, a clear message with the amount ("Saved: Rs 500 spent on Milk").

### 8. Later (after the above works)
- WhatsApp reminder and summary to a person, with the amount.
- Settle up: one tap fills the full balance.
- Export the month as PDF or CSV.

## Not confirmed
Some competitor colours and labels could not be checked from a source (Khatabook home totals, OkCredit buttons, Easy Khata labels). Check them on a phone before copying.

## Built (31 December 2026, in build 22)
- Month card: Budget, Spent, Left; the bar shows "N% of the budget used", amber from 75%, red from 100%; Money in on its own line; "Rs" on amounts.
- Family home: Money out (red) left, Money in (green) right; a separate "Udhaar, all time" card with You will get, You will give, I gave money and I got money; the floating New person button is gone and "Add a person" sits on the People heading.
- House add screen: no people; spending types for Money out, Salary, Gifts, Refund and Other for Money in.
- Person add screen (I gave / I got): the switch reads I gave money / I got money; the person's balance shows once picked; no types; "Pick the person" appears only after Save.
- After saving: "Saved: Rs 500".
- New book: Personal, Family or Business. A book with only you in it shows a person icon and its member count, with no kind label, so a book named Family never reads "Personal". Personal and Family are the same kind of book underneath.
- New book with no name now says "Write a name for the book" instead of doing nothing, and a failed create shows a message.

Not built yet: bigger sizes and words under every icon in Simple mode, the saved message naming the type, This month grouped by date, a number on each book card, and section 8.
