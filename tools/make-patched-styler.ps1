# Builds src\mod\stealth-tether-styler.wh.cpp from the original "Windows 11 Notification Center Styler" 1.8 source
# (m417z, GPL-3.0, https://github.com/ramensoftware/windhawk-mods) with one addition (2026-12-04):
#
#   [has:A|B|C]  in a target element matcher = "this element CONTAINS (anywhere inside it) an element whose
#                AutomationProperties.Name or AutomationProperties.AutomationId is A, B or C".
#
# Why: the Bluetooth tile's ">" button and its label are siblings of the tile button, not inside it, and the styler
# can only walk UP from an element. With [has:] the tile SLOT can be picked by what it contains:
#   GridViewItem[has:Manage Bluetooth devices] > * > TextBlock   = the label of the Bluetooth tile, wherever it is.
# Timing: a rule is checked once when an element appears; the sibling button may not be there/named yet. When a
# [has:] check fails, the element is re-checked at low dispatcher priority (up to 2 one-shot passes).
#
# Also: own mod id "stealth-tether-styler" (so Windhawk never "updates" it back to the original).
param(
  [string]$Original = 'C:\ProgramData\Windhawk\ModsSource\windows-11-notification-center-styler.wh.cpp',
  [string]$Out = (Join-Path (Split-Path $PSScriptRoot -Parent) 'src\mod\stealth-tether-styler.wh.cpp')
)
$ErrorActionPreference = 'Stop'
$s = [IO.File]::ReadAllText($Original)
if ($s -notmatch '//\s*@version\s+1\.8\s') { throw 'Expected styler version 1.8' }
$s = $s -replace "`r`n", "`n"

function Patch([string]$Anchor, [string]$Replacement) {
  $n = ([regex]::Matches($script:s, [regex]::Escape($Anchor))).Count
  if ($n -ne 1) { throw "Anchor found $n times (need 1): $($Anchor.Substring(0, [Math]::Min(60, $Anchor.Length)))" }
  $script:s = $script:s.Replace($Anchor, $Replacement)
}

# 1) header
Patch '// @id              windows-11-notification-center-styler' '// @id              stealth-tether-styler'
Patch '// @name            Windows 11 Notification Center Styler' '// @name            Stealth Tether Styler (Notification Center Styler 1.8 + [has:])'
Patch '// @version         1.8' '// @version         1.8.2'
Patch '// Source code is published under The GNU General Public License v3.0.' @'
// Source code is published under The GNU General Public License v3.0.
//
// Stealth Tether copy (2026-12-04): based on "Windows 11 Notification Center Styler" 1.8 by m417z.
// Changes: target matchers accept [has:A|B] = the element contains an element whose
// AutomationProperties.Name, AutomationId or TextBlock text is A or B (plus a delayed re-check, also used when a
// matched property isn't set yet); works in the Settings app too (SystemSettings.exe); optional tree dump
// (stDumpTree). See tools\make-patched-styler.ps1.
'@

# 2) includes
Patch '#include <winrt/Windows.UI.Xaml.Shapes.h>' @'
#include <winrt/Windows.UI.Xaml.Shapes.h>
#include <winrt/Windows.UI.Xaml.Automation.h>
#include <winrt/Windows.UI.Core.h>
'@

# 3) matcher field
Patch "    int oneBasedIndex = 0;`n    PropertyValuesMaybeUnresolved propertyValues;`n};" @"
    int oneBasedIndex = 0;
    PropertyValuesMaybeUnresolved propertyValues;
    // Stealth Tether: [has:A|B] -- names/automation ids of a required descendant.
    std::vector<std::wstring> hasDescendant;
};
"@

# 4) parser
Patch '                if (rule.find_first_not_of(L"0123456789") == rule.npos) {' @'
                if (rule.substr(0, 4) == L"has:") {
                    auto list = rule.substr(4);
                    while (!list.empty()) {
                        auto bar = list.find(L'|');
                        auto one = TrimStringView(list.substr(0, bar));
                        if (!one.empty()) {
                            result.hasDescendant.push_back(std::wstring(one));
                        }
                        if (bar == list.npos) {
                            break;
                        }
                        list = list.substr(bar + 1);
                    }
                    if (result.hasDescendant.empty()) {
                        throw std::runtime_error("Bad target syntax, empty has:");
                    }
                    break;
                }

                if (rule.find_first_not_of(L"0123456789") == rule.npos) {
'@

# 5) the check + helper
Patch "bool TestElementMatcher(FrameworkElement element," @'
// Stealth Tether: set when a [has:] check fails, so ApplyCustomizations can re-check later.
thread_local bool g_stHasPending = false;
thread_local bool g_stInHasRetry = false;

bool StHasDescendant(DependencyObject parent,
                     const std::vector<std::wstring>& wanted,
                     int depth) {
    if (depth > 12) {
        return false;
    }
    int count = Media::VisualTreeHelper::GetChildrenCount(parent);
    for (int i = 0; i < count; i++) {
        auto child = Media::VisualTreeHelper::GetChild(parent, i);
        if (!child) {
            continue;
        }
        if (auto fe = child.try_as<FrameworkElement>()) {
            std::wstring name(Automation::AutomationProperties::GetName(fe));
            std::wstring id(Automation::AutomationProperties::GetAutomationId(fe));
            // 1.8.2: also the visible text of a TextBlock (e.g. a device name in the Settings app)
            std::wstring text;
            if (auto tb = fe.try_as<Controls::TextBlock>()) {
                text = std::wstring(tb.Text());
            }
            for (const auto& w : wanted) {
                if ((!name.empty() && name == w) || (!id.empty() && id == w) ||
                    (!text.empty() && text == w)) {
                    return true;
                }
            }
        }
        if (StHasDescendant(child, wanted, depth + 1)) {
            return true;
        }
    }
    return false;
}

bool TestElementMatcher(FrameworkElement element,
'@

Patch "    auto elementDo = element.as<DependencyObject>();`n`n    for (const auto& propertyValue : GetResolvedPropertyValues(" @"
    if (!matcher.hasDescendant.empty()) {
        if (!StHasDescendant(element, matcher.hasDescendant, 0)) {
            g_stHasPending = true;
            return false;
        }
    }

    auto elementDo = element.as<DependencyObject>();

    for (const auto& propertyValue : GetResolvedPropertyValues(
"@

# 6) delayed re-check in ApplyCustomizations
Patch @'
    auto resolved = FindElementPropertyOverrides(element, fallbackClassName);
    if (resolved.overridesPerVSG.empty() && resolved.captures.empty()) {
        return;
    }
'@ @'
    g_stHasPending = false;
    auto resolved = FindElementPropertyOverrides(element, fallbackClassName);
    if (g_stHasPending && !g_stInHasRetry) {
        StScheduleHasRetry(elementId, element, fallbackClassName);
    }
    if (resolved.overridesPerVSG.empty() && resolved.captures.empty()) {
        return;
    }
'@

Patch @'
void ApplyCustomizations(ElementId elementId,
                         FrameworkElement element,
                         PCWSTR fallbackClassName) {
    // Merge resource dictionary on first element add.
'@ @'
// Stealth Tether: re-check an element whose [has:] rule failed because its sibling content wasn't there yet.
// Two one-shot low-priority dispatcher passes (the second only if the first still couldn't decide); nothing stays
// registered afterwards, so unloading the mod never leaves a handler behind. Skipped if the element was removed or
// its id was reassigned meanwhile.
void StScheduleHasRetry(ElementId elementId,
                        FrameworkElement element,
                        PCWSTR fallbackClassName,
                        int pass = 1) {
    std::wstring fallback = fallbackClassName ? fallbackClassName : L"";
    winrt::weak_ref<FrameworkElement> weak = element;
    auto run = [elementId, weak, fallback, pass]() {
        auto el = weak.get();
        if (!el || !Media::VisualTreeHelper::GetParent(el)) {
            return;
        }
        bool idValid = false;
        for (auto& [handle, entry] : g_elementIds) {
            if (entry.id == elementId) {
                auto live = entry.element.get();
                idValid = live && live.try_as<FrameworkElement>() == el;
                break;
            }
        }
        if (!idValid) {
            return;
        }
        g_stInHasRetry = true;
        g_stHasPending = false;
        try {
            ApplyCustomizations(elementId, el,
                                fallback.empty() ? nullptr : fallback.c_str());
        } catch (...) {
            Wh_Log(L"[has:] retry error %08X", winrt::to_hresult());
        }
        bool stillPending = g_stHasPending;
        g_stInHasRetry = false;
        if (stillPending && pass < 2) {
            StScheduleHasRetry(elementId, el,
                               fallback.empty() ? nullptr : fallback.c_str(),
                               pass + 1);
        }
    };
    try {
        element.Dispatcher().RunAsync(
            winrt::Windows::UI::Core::CoreDispatcherPriority::Low,
            [run]() { run(); });
    } catch (...) {
        Wh_Log(L"[has:] schedule error %08X", winrt::to_hresult());
    }
}

void ApplyCustomizations(ElementId elementId,
                         FrameworkElement element,
                         PCWSTR fallbackClassName) {
    // Merge resource dictionary on first element add.
'@

# 7) (1.8.2) diagnostics: with the int setting "stDumpTree" = 1 (and LoggingEnabled), every settings change logs the
#    window's whole XAML tree (class, x:Name, automation name/id, TextBlock text) through Wh_Log, to find targets in
#    apps that UI Automation only partly shows (tools\dbwin-listen.ps1 reads it). Off by default; read-only.
Patch "void Wh_ModSettingsChanged() {`n    Wh_Log(L`">`");" @'
void StDumpTree(DependencyObject node, int depth) {
    if (!node || depth > 60) {
        return;
    }
    std::wstring line(depth * 2, L' ');
    line += winrt::get_class_name(node);
    if (auto fe = node.try_as<FrameworkElement>()) {
        if (!fe.Name().empty()) {
            line += L" #" + std::wstring(fe.Name());
        }
        std::wstring an(Automation::AutomationProperties::GetName(fe));
        std::wstring ai(Automation::AutomationProperties::GetAutomationId(fe));
        if (!an.empty()) {
            line += L" [name=" + an + L"]";
        }
        if (!ai.empty()) {
            line += L" [id=" + ai + L"]";
        }
        if (auto tb = fe.try_as<Controls::TextBlock>()) {
            line += L" [text=" + std::wstring(tb.Text()) + L"]";
        }
        if (fe.Visibility() == Visibility::Collapsed) {
            line += L" (collapsed)";
        }
    }
    Wh_Log(L"TREE %s", line.c_str());
    int count = Media::VisualTreeHelper::GetChildrenCount(node);
    for (int i = 0; i < count; i++) {
        StDumpTree(Media::VisualTreeHelper::GetChild(node, i), depth + 1);
    }
}

void Wh_ModSettingsChanged() {
    Wh_Log(L">");

    if (Wh_GetIntSetting(L"stDumpTree")) {
        for (auto hCoreWnd : GetCoreWnds()) {
            RunFromWindowThread(
                hCoreWnd,
                [](PVOID) {
                    try {
                        if (auto content = Window::Current().Content()) {
                            Wh_Log(L"TREE begin");
                            StDumpTree(content, 0);
                            Wh_Log(L"TREE end");
                        }
                    } catch (...) {
                        Wh_Log(L"TREE error %08X", winrt::to_hresult());
                    }
                },
                nullptr);
        }
    }
'@

# 8) (1.8.2) other XAML apps (Settings): find the CoreWindow also as a child window; no stats download there
Patch @'
        (LPARAM)&param);

    return hWnds;
}

PTP_TIMER g_statsTimer;
'@ @'
        (LPARAM)&param);

    // Stealth Tether 1.8.2: in the Settings app the CoreWindow is a CHILD of ApplicationFrameHost's frame window,
    // so the loop above never finds it (settings changes then never reached an open Settings window).
    if (hWnds.empty() && g_target == Target::ShellExperienceHost) {
        EnumWindows(
            [](HWND hTop, LPARAM lParam) -> BOOL {
                EnumChildWindows(
                    hTop,
                    [](HWND hWnd, LPARAM lParam) -> BOOL {
                        auto& list = *(std::vector<HWND>*)lParam;
                        DWORD pid = 0;
                        WCHAR cls[32];
                        if (GetWindowThreadProcessId(hWnd, &pid) &&
                            pid == GetCurrentProcessId() &&
                            GetClassName(hWnd, cls, ARRAYSIZE(cls)) &&
                            _wcsicmp(cls, L"Windows.UI.Core.CoreWindow") == 0 &&
                            std::find(list.begin(), list.end(), hWnd) == list.end()) {
                            list.push_back(hWnd);
                        }
                        return TRUE;
                    },
                    lParam);
                return TRUE;
            },
            (LPARAM)&hWnds);
    }

    return hWnds;
}

PTP_TIMER g_statsTimer;
'@
Patch @'
    if (g_target == Target::ShellExperienceHost) {
        StartStatsTimer();
    }
'@ @'
    // Stealth Tether 1.8.2: no usage-stats download from other apps the mod is loaded into (e.g. Settings)
    if (g_target == Target::ShellExperienceHost && !g_stOtherApp) {
        StartStatsTimer();
    }
'@
Patch @'
                if (_wcsicmp(moduleFileName, L"ShellHost.exe") == 0) {
                    g_target = Target::ShellHost;
                }
'@ @'
                if (_wcsicmp(moduleFileName, L"ShellHost.exe") == 0) {
                    g_target = Target::ShellHost;
                } else if (_wcsicmp(moduleFileName, L"ShellExperienceHost.exe") != 0) {
                    g_stOtherApp = true;
                }
'@
Patch @'
Target g_target;
'@ @'
Target g_target;

// Stealth Tether 1.8.2: loaded into another XAML app (e.g. SystemSettings.exe), handled like ShellExperienceHost
bool g_stOtherApp = false;
'@
Patch @'
    if (g_target == Target::ShellExperienceHost) {
        StopStatsTimer();
    }
'@ @'
    if (g_target == Target::ShellExperienceHost && !g_stOtherApp) {
        StopStatsTimer();
    }
'@

# 10) (1.8.3, made directly in src\mod\stealth-tether-styler.wh.cpp, not by this script) the [after:A|B~S] matcher:
#     StInRunAfter / StHasFilledText, the afterStart/afterStop fields, its parser branch next to has:, and up to 8
#     re-check passes for it (g_stAfterPending). See the comments there.

# 9) (1.8.2) an unset property in a matcher (e.g. an AutomationId given a moment later) is re-checked like [has:]
Patch @'
        } else if (value == DependencyProperty::UnsetValue()) {
            return false;
        }

        auto expectedUnboxed = TryUnboxPropertyValue(propertyValue.second);
'@ @'
        } else if (value == DependencyProperty::UnsetValue()) {
            // Stealth Tether 1.8.2: the property may be set a moment later (e.g. the Settings app gives its
            // Bluetooth switch an AutomationId after the element appears), so re-check later like [has:].
            g_stHasPending = true;
            return false;
        }

        auto expectedUnboxed = TryUnboxPropertyValue(propertyValue.second);
'@

New-Item -ItemType Directory -Force (Split-Path $Out) | Out-Null
[IO.File]::WriteAllText($Out, ($s -replace "`n", "`r`n"), (New-Object Text.UTF8Encoding $false))
"Wrote $Out"

