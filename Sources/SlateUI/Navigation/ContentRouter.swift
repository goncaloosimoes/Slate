import SwiftUI
import SlateCore

struct ContentRouter: View {
    @Environment(NavigationModel.self) private var navigation
    @Environment(WorkspaceModel.self) private var workspace

    var body: some View {
        Group {
            switch navigation.selection {
            case .inbox:
                InboxView()
            case .today:
                TodayView()
            case .upcoming:
                UpcomingView()
            case .projects:
                ProjectsView()
            case .allTasks:
                AllTasksView()
            case .statistics:
                StatisticsView()
            case .notes:
                NotesView()
            case .project(let id):
                if let project = workspace.findProject(id: id) {
                    ProjectDetailView(project: project)
                } else {
                    ProjectsView()
                }
            case .savedFilter(let id):
                SavedFilterView(filterID: id)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(SlateMotion.content, value: navigation.selection)
    }
}
