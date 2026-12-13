.pragma library

function classifyTemp(v) {
    if (v === null || v === undefined) return "unread"
    if (v < 0 || v > 32) return "danger"
    if (v < 10 || v > 22) return "warning"
    return "ideal"
}

function classifyPh(v) {
    if (v === null || v === undefined) return "unread"
    if (v < 4 || v > 10) return "danger"
    if (v < 6.5 || v > 8.5) return "warning"
    return "ideal"
}

function classifyOrp(v) {
    if (v === null || v === undefined) return "unread"
    if (v < 200) return "danger"
    if (v < 650) return "warning"
    return "ideal"
}

function classifyTds(v) {
    if (v === null || v === undefined) return "unread"
    if (v > 2500) return "danger"
    if (v > 1500 || v < 50) return "warning"
    return "ideal"
}
