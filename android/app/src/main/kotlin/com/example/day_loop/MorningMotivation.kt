package com.example.day_loop

import java.time.LocalDate

/** Original prompts: a stable daily rotation, including across month and year boundaries. */
object MorningMotivation {
    private val messages = listOf(
        "Before the day gets busy, choose one thing that matters. What is the smallest step you can take now?",
        "What would make today feel worthwhile? Choose your Top 3, then give the first task five focused minutes.",
        "Turn one good intention into action. Pick a meaningful task and make the first step easy enough to start now.",
        "Picture one thing you would be glad to finish today. Write it down, choose a first step, and begin.",
        "A clear plan gives your energy a direction. Choose what matters today and start with one small win.",
        "You do not need to solve the whole day at once. Choose the next useful action and give it your attention.",
        "Make a little room for what matters. Open your plan and protect ten minutes for your first priority.",
        "A fresh morning is a chance to choose again. What is one promise to yourself you can keep today?",
        "Start before the task feels easy. Open the page, put on your shoes, or write the first sentence.",
        "Let curiosity lead your first step. What could you learn or improve with five focused minutes today?",
        "Choose a direction before choosing a distraction. Write down the task you want to begin first.",
        "Small actions give good ideas somewhere to go. Turn one idea into a task you can start this morning.",
        "Your attention is valuable. Give a little of it to something you will be glad you started.",
        "A useful start can be simple. Clear your space, choose one task, and begin with what you have.",
        "Give your future self one small gift today. Choose a task that will make tomorrow a little easier.",
        "You can begin gently and still move forward. Pick a manageable task and take its first step.",
        "What deserves your best attention today? Choose it before the day fills with other people's priorities.",
        "Progress starts with a specific next step. Replace 'work on it' with one action you can do now.",
        "Make the plan fit the day you actually have. Choose a few meaningful tasks and leave room to breathe.",
        "An imperfect start is still a start. Give one important task five minutes without judging the result.",
        "Notice what is within your control this morning. Choose one helpful action and put it on your plan.",
        "Let today have a clear first chapter. Decide what you will do first and when you will begin.",
        "You have permission to start small. One page, one stretch, or one thoughtful message can be a beginning.",
        "A little preparation makes starting easier. Set out what you need for your first task now.",
        "Choose one thing to finish before adding more. A realistic plan gives your effort a clear destination.",
        "Ask yourself: what matters, what can wait, and what comes first? Let those answers shape your morning.",
        "Today does not need to look like yesterday. Choose one small adjustment that would help you move forward.",
        "Give an important task a place in your day. Pick a time, make the first step clear, and keep it manageable.",
        "Your next step does not have to be impressive. It only needs to help you move toward something you value.",
        "Start with an action you can see. Write the outline, fill the bottle, or prepare the workspace.",
        "What is worth making time for today? Put it on your plan before the small distractions arrive.",
        "A calmer start can still be an active start. Take a breath, choose your task, and begin deliberately.",
        "Break the big task into a smaller doorway. Choose a first step you can finish in ten minutes.",
        "Let your plan support you today. Keep what matters, simplify what you can, and choose where to begin.",
        "You do not need a perfect mood to take a useful step. Try a small action and see how it feels.",
        "Make one good decision easier this morning. Prepare your first task before opening a distraction.",
        "Which task would bring a little relief if you started it? Give that task a small, clear beginning.",
        "Begin with purpose rather than pressure. Choose one thing that matters to you and take it a step forward.",
        "A few focused minutes are a practical place to start. Pick a task and give yourself that small window.",
        "What would you like to thank yourself for tonight? Choose one realistic action toward it this morning.",
        "Today offers room for practice. Pick a skill you care about and plan one small repetition.",
        "Make your intention concrete. Name the task, choose the first action, and decide when to start.",
        "Keep your first step close enough to reach. A smaller task can help you begin something meaningful.",
        "Start where you are, with the time and energy you have. Choose one action that fits this morning.",
        "One thoughtful choice can give your day direction. Choose your first priority and make space for it.",
        "Leave room for progress you can notice. Define one small thing you would like to finish today.",
        "You can care about your goals and your energy. Make a realistic plan that respects both.",
        "What is one task you can make simpler today? Remove an unnecessary step and begin with the essentials.",
        "Your plan is a guide you can adjust. Start with one useful action and check in with yourself along the way.",
        "Choose a little forward motion this morning. Open the task you have been thinking about and take one step.",
        "Bring one good idea out of your head and into your day. Capture it, plan it, and choose a first action.",
        "Give your most meaningful task a quiet moment. Set aside a few minutes and begin without multitasking.",
        "A good morning can include a modest plan. Choose what is enough for today and start there.",
        "Look for the next doable step rather than the whole staircase. Write that step down and give it a try.",
        "What can you prepare now to make later easier? Choose one small action your afternoon self will appreciate.",
        "Let one priority be clear this morning. If the day gets busy, you will know what you wanted to make time for.",
        "Start by showing up for a few minutes. You can decide on the next step after you have begun.",
        "Turn 'sometime today' into a helpful plan. Choose a task, a starting time, and a manageable first step.",
        "Your effort can be steady without being rushed. Pick one meaningful task and give it unhurried attention.",
        "Begin today with a question: what small action would move me toward the life I want? Put that action on your plan."
    )

    fun message(date: LocalDate): String = messages[
        Math.floorMod(date.toEpochDay(), messages.size.toLong()).toInt()
    ]
}
