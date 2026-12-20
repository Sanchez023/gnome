#!/usr/bin/env python3
"""Minimal Qt6 window, used only for toolkit evidence capture (Qt6 Wayland Adwaita decoration)."""
import sys

from PyQt6.QtCore import QTimer
from PyQt6.QtWidgets import QApplication, QLabel, QMainWindow


def main():
    app = QApplication(sys.argv)
    win = QMainWindow()
    win.setWindowTitle('Qt6 Test')
    win.setCentralWidget(QLabel('Qt6 window (Wayland, Adwaita decoration plugin)'))
    win.resize(460, 280)
    win.show()
    QTimer.singleShot(45000, app.quit)  # safety auto-quit
    return app.exec()


if __name__ == '__main__':
    sys.exit(main())
