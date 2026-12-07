package com.bucktrail.android.domain

/** A parità di giorno, prima il movimento più recente per creazione, poi l'ID. */
internal fun <T, Time : Comparable<Time>> movementOrderOnSameDay(
    createdAt: (T) -> Time,
    id: (T) -> String,
): Comparator<T> = compareByDescending(createdAt).thenBy(id)
