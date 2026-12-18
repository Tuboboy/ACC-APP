import SwiftUI
import AppKit

enum MacTab: String, CaseIterable, Identifiable {
    case chk, cmp, web, diag, pkgs, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .chk: return "附表核查"
        case .cmp: return "报告核对"
        case .web: return "爱查查（网页版）"
        case .diag: return "连接诊断"
        case .pkgs: return "历史安装包"
        case .about: return "关于与更新"
        }
    }

    var symbol: String {
        switch self {
        case .chk: return "doc.text.magnifyingglass"
        case .cmp: return "doc.text.badge.checkmark"
        case .web: return "checkmark.seal"
        case .diag: return "antenna.radiowaves.left.and.right"
        case .pkgs: return "shippingbox"
        case .about: return "info.circle"
        }
    }
}

struct MacRootView: View {
    @ObservedObject private var net = MacNet.shared
    @ObservedObject private var web = WebBox.shared
    @State private var tab: MacTab? = .web
    @State private var lineId = ""

    var body: some View {
        NavigationSplitView {
            List(selection: $tab) {
                Section("工作") {
                    Label(MacTab.chk.title, systemImage: MacTab.chk.symbol)
                        .tag(MacTab.chk)
                    Label(MacTab.cmp.title, systemImage: MacTab.cmp.symbol)
                        .tag(MacTab.cmp)
                    Label(MacTab.web.title, systemImage: MacTab.web.symbol)
                        .tag(MacTab.web)
                    Label(MacTab.diag.title, systemImage: MacTab.diag.symbol)
                        .tag(MacTab.diag)
                }
                Section("维护") {
                    Label(MacTab.pkgs.title, systemImage: MacTab.pkgs.symbol)
                        .tag(MacTab.pkgs)
                    Label(MacTab.about.title, systemImage: MacTab.about.symbol)
                        .tag(MacTab.about)
                }
            }
            .listStyle(.sidebar)
            .frame(minWidth: 208)
        } detail: {
            switch tab ?? .chk {
            case .chk:
                MacChkPane()
            case .cmp:
                MacCmpPane()
            case .web:
                WebPane(net: net, web: web)
            case .diag:
                MacDiagnosticsView(net: net)
            case .pkgs:
                MacPackagesView()
            case .about:
                MacAboutView()
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button {
                    web.back()
                } label: {
                    Image(systemName: "chevron.left")
                }
                .disabled(!web.canBack)

                Button {
                    web.forward()
                } label: {
                    Image(systemName: "chevron.right")
                }
                .disabled(!web.canForward)

                Button {
                    web.reload()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Picker("线路", selection: $lineId) {
                    ForEach(net.lines) { l in
                        Text(l.label + (l.ok ? "（" + l.msText + "）" : "（不通）"))
                            .tag(l.id)
                    }
                }
                .frame(width: 190)
                .onChange(of: lineId) { v in
                    guard !v.isEmpty, let l = net.lines.first(where: { $0.id == v }) else { return }
                    net.base = l.url
                    web.load(l.url + "/acc.html")
                }

                Button {
                    net.probeAll()
                    if let l = net.lines.first(where: { $0.ok }) {
                        web.load(l.url + "/acc.html")
                    }
                } label: {
                    Label("重新检测线路", systemImage: "point.3.connected.trianglepath.dotted")
                }
                .disabled(net.testing)
            }
        }
        .onAppear {
            WebController.shared.boot()
            if lineId.isEmpty {
                lineId = net.lines.first(where: { $0.url == net.base })?.id ?? "v4"
            }
            if web.web.url == nil {
                web.load(net.base + "/acc.html")
                net.probeAll()
            }
        }
    }
}
