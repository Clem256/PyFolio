from PySide6.QtCore import Qt, Signal
from PySide6.QtWidgets import (
    QDialog, QVBoxLayout, QHBoxLayout, QFormLayout, QLabel, QComboBox, QCheckBox,
    QSpinBox, QPushButton, QMessageBox,
)


class SettingsDialog(QDialog):
    clearCacheRequested = Signal()
    pruneMissingRequested = Signal()

    def __init__(self, settings, parent=None):
        super().__init__(parent)
        self.settings = settings
        self.setWindowTitle("Settings")
        self.setMinimumWidth(480)
        self.ctrl = {}

        root = QVBoxLayout(self)
        root.setContentsMargins(26, 22, 26, 20)
        root.setSpacing(10)

        f = self._section(root, "Appearance")
        self._combo(f, "theme", "Theme", [("Light", "light"), ("Dark", "dark")])
        self._spin(f, "font_size", "Text size", 8, 16, " pt")
        self._check(f, "shadow", "Page shadow")

        f = self._section(root, "Reading")
        self._combo(f, "fit_mode", "Fit",
                    [("Fit to page", "page"), ("Fit to width", "width"), ("Custom zoom", "zoom")])
        self._check(f, "double", "Double page")
        self._check(f, "rtl", "Right-to-left reading (manga)")
        self._spin(f, "zoom_step", "Zoom step", 5, 50, "%")
        self._check(f, "hide_chrome_on_open", "Hide toolbars when opening a book")

        f = self._section(root, "Navigation")
        self._check(f, "click_nav", "Click the page edges to turn pages")
        self._spin(f, "click_zone", "Click zone width", 10, 45, "%")
        self._check(f, "wheel_turns", "Mouse wheel turns pages")
        self.ctrl["click_nav"][0].toggled.connect(self.ctrl["click_zone"][0].setEnabled)

        f = self._section(root, "General")
        self._check(f, "reopen_last", "Reopen the last book at launch")
        b_cache = QPushButton("Clear cover cache")
        b_cache.clicked.connect(self.clearCacheRequested.emit)
        f.addRow(b_cache)
        b_prune = QPushButton("Remove missing books")
        b_prune.setToolTip("Removes from the library any books whose file no longer exists.")
        b_prune.clicked.connect(self.pruneMissingRequested.emit)
        f.addRow(b_prune)

        root.addSpacing(8)
        row = QHBoxLayout()
        b_reset = QPushButton("Reset")
        b_reset.clicked.connect(self._reset)
        b_close = QPushButton("Close")
        b_close.setObjectName("primary")
        b_close.setDefault(True)
        b_close.clicked.connect(self.accept)
        row.addWidget(b_reset)
        row.addStretch(1)
        row.addWidget(b_close)
        root.addLayout(row)

        self._load()

    def _section(self, root, title):
        lbl = QLabel(title)
        lbl.setObjectName("h2")
        root.addSpacing(6)
        root.addWidget(lbl)
        form = QFormLayout()
        form.setHorizontalSpacing(18)
        form.setVerticalSpacing(10)
        form.setLabelAlignment(Qt.AlignLeft)
        root.addLayout(form)
        return form

    def _combo(self, form, key, label, items):
        w = QComboBox()
        for text, value in items:
            w.addItem(text, value)
        w.currentIndexChanged.connect(lambda i, k=key, w=w: self.settings.set(k, w.itemData(i)))
        form.addRow(label, w)
        self.ctrl[key] = (w, "combo")

    def _check(self, form, key, text):
        w = QCheckBox(text)
        w.toggled.connect(lambda on, k=key: self.settings.set(k, bool(on)))
        form.addRow(w)
        self.ctrl[key] = (w, "check")

    def _spin(self, form, key, label, lo, hi, suffix):
        w = QSpinBox()
        w.setRange(lo, hi)
        w.setSuffix(suffix)
        w.valueChanged.connect(lambda v, k=key: self.settings.set(k, int(v)))
        form.addRow(label, w)
        self.ctrl[key] = (w, "spin")

    def _load(self):
        s = self.settings
        for key, (w, kind) in self.ctrl.items():
            w.blockSignals(True)
            if kind == "combo":
                w.setCurrentIndex(max(0, w.findData(s[key])))
            elif kind == "check":
                w.setChecked(bool(s[key]))
            else:
                w.setValue(int(s[key]))
            w.blockSignals(False)
        self.ctrl["click_zone"][0].setEnabled(bool(s["click_nav"]))

    def _reset(self):
        if QMessageBox.question(self, "Reset",
                                "Restore all settings to their defaults?") != QMessageBox.Yes:
            return
        self.settings.reset(list(self.ctrl))
        self._load()
