# Verify the answer

Open Final Data and find Scout. With source Cost 2, DisplayCost should read **Cost: 2**; Guardian with Cost 5 should read **Cost: 5**. Check that the source DisplayCost cells remain blank.

Now change Scout's Cost to 3 and commit the edit. The row is processed again, so its final label should become **Cost: 3**. Save the valid result.

In the practice copy, try a nonnumeric Cost. The assertion gives a specific error rather than producing a misleading label. A failed ordinary row-processing edit is rolled back; read the error and check the retained source value before continuing.

If your game permits blank costs, change the rule deliberately and test that case. Do not silently turn every invalid string into zero just to make the error disappear.

![Final Data is where you inspect the result. This capture shows existing Run Bun! values; the Cost and DisplayCost exercise above has not been applied to this game.](/FinalData.png)
