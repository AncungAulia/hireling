cd "$(wslpath "C:\Users\MSI-CYBORG\AppData\Local\Temp\claude\4871eae28fe3abe5\f6fd080e-75b5-42f5-a4b0-f8f1c11e181b\scratchpad\render75-wt\sc")"
gno test ./r/hireling/v1 -run "$1" -v 2>&1 | grep -v "GAS:" | grep -v '^\s*$' | cut -c1-300 | head -${2:-30}
