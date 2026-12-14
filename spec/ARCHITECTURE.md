

## General

- DO NOT use @variables in specs, alert when they are found
- DO prefer 1-3 assertions per specification, at the slight cost of performance
- DO prefer small in-line scenarious rather than complex shared scenarious when possible
- DO NOT add to shared scenarious unless absolutely necessary
- DO NOT shortcut the primary useage (UI) with non Rails-native work-arounds for performance, testing state is critical


## Performance

- DO use parallel spec runs/gem setup when useful in benchmarking
- When performance (> 20 seconds) hits would be multiplicative, > 3 assertions are considerable
