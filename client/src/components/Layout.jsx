import { useState } from "react";
import { NavLink, Outlet } from "react-router-dom";
import {
  ClipboardList, ClipboardCheck, LayoutDashboard, Trophy, Users, UserCog, Palette,
  Sun, Moon, LogOut, PanelLeftClose, PanelLeftOpen,
} from "lucide-react";
import { useAuth } from "../context/AuthContext";
import { useTheme } from "../context/ThemeContext";
import { useNotifications } from "../hooks/useNotifications";
import { useDialog } from "./Dialog";
import Logo from "./Logo";

const groups = [
  ["Main", [
    { to: "/", label: "Repairs", icon: ClipboardList, end: true },
    { to: "/to-verify", label: "To Verify", icon: ClipboardCheck, roles: ["admin", "user"] },
    { to: "/dashboard", label: "Dashboard", icon: LayoutDashboard },
    { to: "/leaderboard", label: "Leaderboard", icon: Trophy },
  ]],
  ["Account", [
    { to: "/team", label: "Team", icon: Users, roles: ["admin"] },
    { to: "/account", label: "Account", icon: UserCog },
    { to: "/appearance", label: "Appearance", icon: Palette, desktopOnly: true },
  ]],
];

function readCollapsed() {
  try {
    const saved = localStorage.getItem("grm-nav");
    if (saved) return saved === "1";
  } catch { /* ignore */ }
  return window.innerWidth < 1100;
}

export default function Layout() {
  const { profile, logout } = useAuth();
  const { isDark, setMode } = useTheme();
  const { confirm } = useDialog();
  const [collapsed, setCollapsed] = useState(readCollapsed);
  useNotifications();

  const allowed = (l) => !l.roles || l.roles.includes(profile.role);
  const mobileLinks = groups.flatMap(([, l]) => l).filter((l) => allowed(l) && !l.desktopOnly);

  function toggle() {
    setCollapsed(!collapsed);
    try { localStorage.setItem("grm-nav", collapsed ? "0" : "1"); } catch { /* ignore */ }
  }

  async function handleLogout() {
    const ok = await confirm({
      title: "Sign out?",
      message: "You'll need to sign in again to continue.",
      confirmText: "Sign out",
      tone: "warning",
    });
    if (ok) logout();
  }

  const ToggleIcon = collapsed ? PanelLeftOpen : PanelLeftClose;

  return (
    <div className={`shell ${collapsed ? "collapsed" : ""}`}>
      <aside className="sidebar">
        <button type="button" className="nav-toggle" onClick={toggle}
          title={collapsed ? "Expand menu" : "Shrink menu"}
          aria-label={collapsed ? "Expand menu" : "Shrink menu"} aria-expanded={!collapsed}>
          <ToggleIcon size={15} />
        </button>

        <div className="brand">
          <Logo size={32} />
          <div className="brand-text">GRM Repair<small>Repair Service</small></div>
        </div>

        <nav className="nav">
          {groups.map(([title, links]) => (
            <div className="nav-group" key={title}>
              <div className="nav-title">{title}</div>
              {links.filter(allowed).map(({ to, label, icon: Icon, end }) => (
                <NavLink key={to} to={to} end={end} className="nav-link" title={label}>
                  <Icon size={17} />
                  <span className="nav-label">{label}</span>
                </NavLink>
              ))}
            </div>
          ))}
        </nav>

        <div className="mode-pill" role="group" aria-label="Color mode">
          <button type="button" className={!isDark ? "on" : ""} onClick={() => setMode("light")} title="Light mode">
            <Sun size={15} />
          </button>
          <button type="button" className={isDark ? "on" : ""} onClick={() => setMode("dark")} title="Dark mode">
            <Moon size={15} />
          </button>
        </div>

        <div className="user-box">
          <div className="avatar">{profile.name?.[0]?.toUpperCase() || "?"}</div>
          <div className="user-info">
            <strong>{profile.name}</strong>
            <span className="role">{profile.email}</span>
          </div>
          <button className="icon-btn dark" onClick={handleLogout} title="Sign out">
            <LogOut size={16} />
          </button>
        </div>
      </aside>

      <header className="mobile-top">
        <div className="brand">
          <Logo size={30} />
          <span className="brand-text">GRM Repair</span>
        </div>
        <div className="mobile-top-actions">
          <button className="icon-btn dark" onClick={() => setMode(isDark ? "light" : "dark")} title="Light / dark">
            {isDark ? <Sun size={20} /> : <Moon size={20} />}
          </button>
          <NavLink to="/appearance" className="icon-btn dark" title="Appearance">
            <Palette size={20} />
          </NavLink>
          <button className="icon-btn dark" onClick={handleLogout} title="Sign out">
            <LogOut size={20} />
          </button>
        </div>
      </header>

      <main className="main">
        <Outlet />
      </main>

      <nav className="bottom-nav">
        {mobileLinks.map(({ to, label, icon: Icon, end }) => (
          <NavLink key={to} to={to} end={end} className="tab">
            <Icon size={21} />
            <span>{label}</span>
          </NavLink>
        ))}
      </nav>
    </div>
  );
}