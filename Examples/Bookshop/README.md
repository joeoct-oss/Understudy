# Bookshop

The logic of a small bookshop app, tested with Understudy the way your own project could be. Read a file in `Sources` beside the test of the same name.

| The app's code | What it does | What its tests show |
|---|---|---|
| [`SearchScreen`](Sources/Bookshop/SearchScreen.swift) | Searches once the reader stops typing | [Move a test clock, hold an answer, and prove that an old answer never replaces a newer one](Tests/BookshopTests/SearchScreenTests.swift) |
| [`Checkout`](Sources/Bookshop/Checkout.swift) | Charges, keeps the books, counts the sale | [Read calls, expect none, check the order across three doubles, and throw a typed error](Tests/BookshopTests/CheckoutTests.swift) |
| [`BookshopClient`](Sources/Bookshop/BookshopClient.swift) | Asks the server, and tries again when it is busy | [Answer with a recorded JSON file, fail twice, and wait without waiting](Tests/BookshopTests/BookshopClientTests.swift) |
| [`PriceTag`](Sources/Bookshop/PriceTag.swift) | Writes a price in the reader's currency | [Double a property, and build values with `@Sample`](Tests/BookshopTests/PriceTagTests.swift) |

The doubles are together in [`Doubles.swift`](Tests/BookshopTests/Doubles.swift). None of them has a body: the macros write it.

## Run it

From this folder, with a Swift 6 toolchain:

```sh
swift test
```

The package uses the Understudy in this checkout. In a project of your own, name the release instead, as [the first tutorial](https://understudy.yousefmohamed.com/tutorials/understudy/writeyourfirsttestdouble/) shows.
