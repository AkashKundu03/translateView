//
//  ContentView.swift
//  translateView
//
//  Created by Akash Kundu on 26/10/25.
//
import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {          // optional, but handy for large titles
            TranslateWorkspaceView()
                .navigationTitle("Translate")
                .navigationBarTitleDisplayMode(.large)
        }
    }
}

#Preview { ContentView() }
